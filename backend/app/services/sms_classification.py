"""Optional ML classification alongside the deterministic SMS parser.

The classifier supplies transaction confidence and coarse labels. The existing
rule parser remains the source of extracted amounts, dates, and merchant data.
"""
from __future__ import annotations

from functools import lru_cache
from pathlib import Path

from app.ml.sms_ml import Prediction, SmsClassifier

MODEL_DIR = Path(__file__).resolve().parents[1] / "ml"


@lru_cache(maxsize=1)
def _load_classifier() -> SmsClassifier:
    return SmsClassifier.load(MODEL_DIR)


def classify_sms(sender: str, text: str) -> Prediction:
    """Classify one SMS using the bundled model artifacts."""
    return _load_classifier().predict(sender, text)


def clear_classifier_cache() -> None:
    """Clear the cached model, useful after deploying newly trained artifacts."""
    _load_classifier.cache_clear()
