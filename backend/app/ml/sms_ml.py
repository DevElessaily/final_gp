"""TF-IDF + logistic regression classifiers for SMS.

Four small models share one TF-IDF vectoriser:

* ``is_transaction``  transaction vs ignore (OTP, promo, phishing, ...)
* ``type``            purchase, atm_withdrawal, transfer_in, otp, promo, ...
* ``category``        Groceries, Restaurants, Income, ... (transactions only)
* ``direction``       debit / credit                      (transactions only)

``build_text`` is the single place where raw SMS become model input, so
training and inference can never drift apart. It masks everything that should
not be memorised (amounts, dates, times, ids, account digits) while keeping
the signal (merchant words, currency, magnitude of the amount, sender).
"""
from __future__ import annotations

import json
import re
from dataclasses import dataclass
from pathlib import Path
from typing import Sequence

import joblib
import numpy as np
from sklearn.feature_extraction.text import TfidfVectorizer
from sklearn.pipeline import FeatureUnion

TASKS = ("is_transaction", "type", "category", "direction")

# --------------------------------------------------------------------------
# Text preparation
# --------------------------------------------------------------------------
_MAP = {ord(a): str(i) for i, a in enumerate("٠١٢٣٤٥٦٧٨٩")}
_MAP.update({ord(a): str(i) for i, a in enumerate("۰۱۲۳۴۵۶۷۸۹")})
_MAP.update({ord("٫"): ".", ord("٬"): ","})
_MAP.update({ord("أ"): "ا", ord("إ"): "ا", ord("آ"): "ا", ord("ى"): "ي", ord("ة"): "ه"})

_INVISIBLE = re.compile("[\u200b-\u200f\u202a-\u202e\u2066-\u2069\ufeff\u0640]")
_MONTHS = "jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec"

_URL = re.compile(r"https?://\S+|www\.\S+")
_ID = re.compile(r"\b(?=[a-z0-9]*\d)(?=[a-z0-9]*[a-z])[a-z0-9]{6,}\b")
_TIME = re.compile(r"\b\d{1,2}:\d{2}(?::\d{2})?\b")
_DATE_NAMED = re.compile(rf"\b\d{{1,2}}[-/ ](?:{_MONTHS})[a-z]*[-/ ]\d{{2,4}}\b")
_DATE_NUM = re.compile(r"\b\d{1,4}[/\-.]\d{1,2}[/\-.]\d{1,4}\b")
_AMOUNT = re.compile(r"\b\d{1,3}(?:,\d{3})+(?:\.\d+)?\b|\b\d+\.\d+\b")
_INT = re.compile(r"\b\d+\b")


def _amount_token(match: re.Match[str]) -> str:
    integer_part = match.group(0).split(".")[0].replace(",", "")
    return f" amt{min(len(integer_part), 8)} "


def _int_token(match: re.Match[str]) -> str:
    n = len(match.group(0))
    return " nlong " if n >= 5 else f" num{n} "


def sender_tokens(sender: str) -> str:
    """Coarse, stable sender features: the bank name and named-vs-phone."""
    sender = (sender or "").strip()
    if re.fullmatch(r"\+?\d{6,}", sender):
        return "snd_phone snd_kind_phone"
    key = re.sub(r"[^a-z0-9]", "", sender.lower()) or "unknown"
    return f"snd_{key} snd_kind_named"


def mask_text(text: str) -> str:
    text = _INVISIBLE.sub("", text or "").translate(_MAP).lower()
    text = _URL.sub(" urltok ", text)
    text = _ID.sub(" idtok ", text)
    text = _TIME.sub(" timetok ", text)
    text = _DATE_NAMED.sub(" datetok ", text)
    text = _DATE_NUM.sub(" datetok ", text)
    text = _AMOUNT.sub(_amount_token, text)
    text = _INT.sub(_int_token, text)
    return re.sub(r"\s+", " ", text).strip()


def build_text(sender: str, text: str, use_sender: bool = True) -> str:
    masked = mask_text(text)
    return f"{sender_tokens(sender)} | {masked}" if use_sender else masked


# --------------------------------------------------------------------------
# Vectoriser
# --------------------------------------------------------------------------
def make_vectorizer() -> FeatureUnion:
    return FeatureUnion(
        [
            (
                "char",
                TfidfVectorizer(
                    analyzer="char_wb", ngram_range=(2, 5), min_df=2,
                    sublinear_tf=True, max_features=120_000, dtype=np.float32,
                ),
            ),
            (
                "word",
                TfidfVectorizer(
                    analyzer="word", ngram_range=(1, 2), min_df=2,
                    sublinear_tf=True, token_pattern=r"(?u)\b\w+\b",
                    max_features=60_000, dtype=np.float32,
                ),
            ),
        ]
    )


# --------------------------------------------------------------------------
# Inference
# --------------------------------------------------------------------------
@dataclass(frozen=True)
class Prediction:
    p_transaction: float
    decision: str                       # "accept" | "review" | "ignore"
    type: str
    type_prob: float
    category: str | None = None
    category_prob: float | None = None
    direction: str | None = None
    direction_prob: float | None = None
    top_categories: tuple[tuple[str, float], ...] = ()


class SmsClassifier:
    def __init__(
        self,
        vectorizer: FeatureUnion,
        models: dict,
        config: dict,
    ) -> None:
        self.vectorizer = vectorizer
        self.models = models
        self.config = config

    # ---- persistence -----------------------------------------------------
    def save(self, directory: str | Path) -> None:
        directory = Path(directory)
        directory.mkdir(parents=True, exist_ok=True)
        joblib.dump(self.vectorizer, directory / "vectorizer.joblib", compress=3)
        for task, model in self.models.items():
            joblib.dump(model, directory / f"{task}.joblib", compress=3)
        (directory / "config.json").write_text(
            json.dumps(self.config, indent=2, ensure_ascii=False), encoding="utf-8"
        )

    @classmethod
    def load(cls, directory: str | Path) -> "SmsClassifier":
        directory = Path(directory)
        config = json.loads((directory / "config.json").read_text(encoding="utf-8"))
        return cls(
            joblib.load(directory / "vectorizer.joblib"),
            {t: joblib.load(directory / f"{t}.joblib") for t in TASKS},
            config,
        )

    # ---- prediction ------------------------------------------------------
    def predict_many(self, items: Sequence[tuple[str, str]]) -> list[Prediction]:
        use_sender = self.config.get("use_sender", True)
        texts = [build_text(s, t, use_sender) for s, t in items]
        X = self.vectorizer.transform(texts)

        gate = self.models["is_transaction"]
        p_txn = gate.predict_proba(X)[:, list(gate.classes_).index("transaction")]

        types = self.models["type"].predict_proba(X)
        cats = self.models["category"].predict_proba(X)
        dirs = self.models["direction"].predict_proba(X)
        type_classes = self.models["type"].classes_
        cat_classes = self.models["category"].classes_
        dir_classes = self.models["direction"].classes_

        accept = self.config["accept_threshold"]
        ignore = self.config["ignore_threshold"]

        out: list[Prediction] = []
        for i, p in enumerate(p_txn):
            decision = "accept" if p >= accept else "ignore" if p < ignore else "review"
            ti = int(np.argmax(types[i]))
            base = dict(
                p_transaction=float(p),
                decision=decision,
                type=str(type_classes[ti]),
                type_prob=float(types[i][ti]),
            )
            if decision != "ignore":
                ci = int(np.argmax(cats[i]))
                di = int(np.argmax(dirs[i]))
                order = np.argsort(cats[i])[::-1][:3]
                base.update(
                    category=str(cat_classes[ci]),
                    category_prob=float(cats[i][ci]),
                    direction=str(dir_classes[di]),
                    direction_prob=float(dirs[i][di]),
                    top_categories=tuple(
                        (str(cat_classes[j]), float(cats[i][j])) for j in order
                    ),
                )
            out.append(Prediction(**base))
        return out

    def predict(self, sender: str, text: str) -> Prediction:
        return self.predict_many([(sender, text)])[0]
