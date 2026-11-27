"""Train the SMS classifiers (TF-IDF + logistic regression) and evaluate them.

    python backend/app/ml/train_sms_models.py

Method
------
* Hyper-parameter C is chosen by GroupKFold on the TRAIN split, grouped by
  ``template_id``, so a template never appears in both fit and score folds.
* The final models are fitted on train + validation and scored on
  ``test_unseen_template`` (formats never seen), ``test_unseen_merchant``
  (new merchants on known formats) and ``real_test`` (real messages).
* The accept / ignore thresholds for the ``is_transaction`` gate come from
  out-of-fold probabilities, not from the test sets.
* The backend's rule-based parser is scored on the same rows as a baseline.
"""
from __future__ import annotations

import argparse
import json
import sys
import time
from collections import defaultdict
from pathlib import Path

import numpy as np
from sklearn.linear_model import LogisticRegression
from sklearn.metrics import accuracy_score, f1_score, precision_recall_fscore_support
from sklearn.model_selection import GroupKFold, cross_val_predict

try:  # Support both ``python train_sms_models.py`` and ``python -m app.ml.train_sms_models``.
    from .sms_ml import SmsClassifier, TASKS, build_text, make_vectorizer
except ImportError:  # pragma: no cover - direct script execution
    from sms_ml import SmsClassifier, TASKS, build_text, make_vectorizer

HERE = Path(__file__).resolve().parent
DATA_DIR = HERE / "data"

TEST_SPLITS = ("test_unseen_template", "test_unseen_merchant")


# --------------------------------------------------------------------------
# Labels
# --------------------------------------------------------------------------
def label_for(task: str, row: dict) -> str | None:
    if task == "is_transaction":
        return "transaction" if row["is_transaction"] else "ignore"
    if task == "type":
        return row["type"]
    if not row["is_transaction"]:
        return None  # category / direction exist only for transactions
    return row[task]


def subset(task: str, rows: list[dict]) -> tuple[list[int], list[str]]:
    idx, labels = [], []
    for i, row in enumerate(rows):
        label = label_for(task, row)
        if label is not None:
            idx.append(i)
            labels.append(label)
    return idx, labels


def new_model(C: float) -> LogisticRegression:
    return LogisticRegression(
        C=C, max_iter=400, class_weight="balanced", solver="lbfgs"
    )


# --------------------------------------------------------------------------
# Evaluation helpers
# --------------------------------------------------------------------------
def score(y_true, y_pred) -> dict:
    return {
        "n": len(y_true),
        "accuracy": round(float(accuracy_score(y_true, y_pred)), 4),
        "macro_f1": round(float(f1_score(y_true, y_pred, average="macro")), 4),
    }


def threshold_table(p, y_true_is_txn, thresholds=(0.5, 0.7, 0.8, 0.9, 0.95, 0.99)):
    p = np.asarray(p)
    truth = np.asarray(y_true_is_txn, dtype=bool)
    rows = []
    for t in thresholds:
        accepted = p >= t
        tp = int((accepted & truth).sum())
        precision = tp / accepted.sum() if accepted.any() else 1.0
        recall = tp / truth.sum() if truth.any() else 0.0
        rows.append(
            {
                "threshold": t,
                "precision": round(float(precision), 4),
                "recall": round(float(recall), 4),
                "false_accepts": int((accepted & ~truth).sum()),
            }
        )
    return rows


def pick_thresholds(p_oof, truth, min_precision=0.99, max_missed=0.01):
    """accept: lowest t with precision >= min_precision.
    ignore: highest t such that at most ``max_missed`` of true transactions fall below it."""
    p_oof = np.asarray(p_oof)
    truth = np.asarray(truth, dtype=bool)
    grid = np.round(np.arange(0.05, 1.0, 0.01), 2)

    accept = 0.99
    for t in grid:
        accepted = p_oof >= t
        if accepted.any() and (accepted & truth).sum() / accepted.sum() >= min_precision:
            accept = float(t)
            break

    ignore = 0.05
    for t in grid:
        if (p_oof[truth] < t).mean() <= max_missed:
            ignore = float(t)
        else:
            break
    return min(ignore, accept), accept


def worst_templates(rows, y_true, y_pred, limit=8, below=0.97):
    by_template = defaultdict(lambda: [0, 0])
    for row, t, p in zip(rows, y_true, y_pred):
        stats = by_template[row["template_id"]]
        stats[0] += 1
        stats[1] += int(t == p)
    scored = [
        (tid, n, ok / n) for tid, (n, ok) in by_template.items() if ok / n < below
    ]
    scored.sort(key=lambda x: x[2])
    return [
        {"template_id": tid, "n": n, "accuracy": round(acc, 3)}
        for tid, n, acc in scored[:limit]
    ]


# --------------------------------------------------------------------------
# Rule-parser baseline
# --------------------------------------------------------------------------
def rule_baseline(rows: list[dict]) -> dict | None:
    try:
        from app.services.sms_parser import parse_transaction_sms
    except ImportError:
        # The backend package root is ``backend`` when invoked as a script.
        sys.path.insert(0, str(HERE.parents[1]))
        try:
            from app.services.sms_parser import parse_transaction_sms
        except ImportError:
            return None

    parsed = [parse_transaction_sms(r["sender"], r["text"]) for r in rows]
    truth = np.array([r["is_transaction"] for r in rows])
    pred = np.array([p is not None for p in parsed])

    precision, recall, f1, _ = precision_recall_fscore_support(
        truth, pred, average="binary", zero_division=0
    )
    both = [(r, p) for r, p in zip(rows, parsed) if r["is_transaction"] and p is not None]
    dir_ok = sum(
        (p.db_type == "withdrawal") == (r["direction"] == "debit") for r, p in both
    )
    return {
        "is_transaction_accuracy": round(float((truth == pred).mean()), 4),
        "transaction_precision": round(float(precision), 4),
        "transaction_recall": round(float(recall), 4),
        "transaction_f1": round(float(f1), 4),
        "direction_accuracy_on_parsed": round(dir_ok / len(both), 4) if both else None,
        "n": len(rows),
    }


# --------------------------------------------------------------------------
# Main
# --------------------------------------------------------------------------
def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--data", type=Path, default=DATA_DIR / "sms_dataset.json")
    ap.add_argument("--real", type=Path, default=DATA_DIR / "real_sms_test.json")
    ap.add_argument("--out", type=Path, default=HERE)
    ap.add_argument("--grid", default="3,30", help="comma separated C values")
    ap.add_argument("--folds", type=int, default=4)
    ap.add_argument("--no-sender", action="store_true",
                    help="do not give the sender to the model")
    args = ap.parse_args()

    use_sender = not args.no_sender
    grid = [float(x) for x in args.grid.split(",")]

    rows = json.loads(Path(args.data).read_text(encoding="utf-8"))
    real_path = Path(args.real)
    real_rows = json.loads(real_path.read_text(encoding="utf-8")) if real_path.exists() else []

    train = [r for r in rows if r["split"] == "train"]
    fit_rows = [r for r in rows if r["split"] in ("train", "validation")]
    tests = {s: [r for r in rows if r["split"] == s] for s in TEST_SPLITS}
    if real_rows:
        tests["real_test"] = real_rows

    print(f"train={len(train)} fit(train+val)={len(fit_rows)} "
          + " ".join(f"{k}={len(v)}" for k, v in tests.items()))

    # ---- choose C by template-grouped CV on train ------------------------
    started = time.time()
    cv_vec = make_vectorizer()
    X_cv = cv_vec.fit_transform([build_text(r["sender"], r["text"], use_sender) for r in train])
    groups_all = np.array([r["template_id"] for r in train])

    chosen: dict[str, float] = {}
    cv_report: dict[str, dict] = {}
    oof_gate = None

    for task in TASKS:
        idx, labels = subset(task, train)
        Xt, yt, gt = X_cv[idx], np.array(labels), groups_all[idx]
        best = (-1.0, grid[0], None)
        cv_report[task] = {}
        for C in grid:
            proba = cross_val_predict(
                new_model(C), Xt, yt, groups=gt,
                cv=GroupKFold(n_splits=args.folds), method="predict_proba",
            )
            classes = np.array(sorted(set(labels)))
            pred = classes[proba.argmax(axis=1)]
            f1 = f1_score(yt, pred, average="macro")
            cv_report[task][str(C)] = round(float(f1), 4)
            print(f"  cv {task:15s} C={C:<5g} macro_f1={f1:.4f}  ({time.time()-started:.0f}s)")
            if f1 > best[0]:
                best = (f1, C, proba)
        chosen[task] = best[1]
        if task == "is_transaction":
            classes = sorted(set(labels))
            oof_gate = (best[2][:, classes.index("transaction")], yt == "transaction")

    ignore_t, accept_t = pick_thresholds(*oof_gate)
    print(f"chosen C: {chosen}  thresholds: ignore<{ignore_t} accept>={accept_t}")

    # ---- final fit on train + validation ---------------------------------
    vec = make_vectorizer()
    X_fit = vec.fit_transform([build_text(r["sender"], r["text"], use_sender) for r in fit_rows])
    models = {}
    for task in TASKS:
        idx, labels = subset(task, fit_rows)
        models[task] = new_model(chosen[task]).fit(X_fit[idx], labels)

    config = {
        "use_sender": use_sender,
        "chosen_C": chosen,
        "accept_threshold": accept_t,
        "ignore_threshold": ignore_t,
        "threshold_rule": "accept: OOF precision >= 0.99; ignore: <= 1% of transactions below",
    }
    clf = SmsClassifier(vec, models, config)

    # ---- evaluate ---------------------------------------------------------
    metrics: dict = {"config": config, "cv_macro_f1": cv_report, "splits": {}}
    for split, split_rows in tests.items():
        X = vec.transform([build_text(r["sender"], r["text"], use_sender) for r in split_rows])
        entry: dict = {"n": len(split_rows), "tasks": {}}

        for task in TASKS:
            idx, labels = subset(task, split_rows)
            if not idx:
                continue
            pred = models[task].predict(X[idx])
            result = score(labels, pred)
            result["worst_templates"] = worst_templates(
                [split_rows[i] for i in idx], labels, pred
            )
            entry["tasks"][task] = result

        gate = models["is_transaction"]
        p_txn = gate.predict_proba(X)[:, list(gate.classes_).index("transaction")]
        truth = [r["is_transaction"] for r in split_rows]
        entry["gate_thresholds"] = threshold_table(p_txn, truth)
        p, r_, f, _ = precision_recall_fscore_support(
            truth, p_txn >= 0.5, average="binary", zero_division=0
        )
        entry["tasks"]["is_transaction"].update(
            precision=round(float(p), 4), recall=round(float(r_), 4), f1=round(float(f), 4)
        )

        decisions = [d.decision for d in clf.predict_many([(r["sender"], r["text"]) for r in split_rows])]
        entry["decision_counts"] = {d: decisions.count(d) for d in ("accept", "review", "ignore")}
        entry["rule_baseline"] = rule_baseline(split_rows)
        metrics["splits"][split] = entry

    out = Path(args.out)
    clf.save(out)
    (out / "metrics.json").write_text(
        json.dumps(metrics, indent=2, ensure_ascii=False), encoding="utf-8"
    )
    write_report(metrics, out / "REPORT.md")
    print(f"saved to {out}/  ({time.time()-started:.0f}s total)")


def write_report(metrics: dict, path: Path) -> None:
    lines = ["# SMS model report", ""]
    cfg = metrics["config"]
    lines += [
        f"Chosen C: `{cfg['chosen_C']}`  |  sender used: `{cfg['use_sender']}`  |  "
        f"accept >= {cfg['accept_threshold']}, ignore < {cfg['ignore_threshold']}",
        "",
        "## Accuracy / macro-F1 by split",
        "",
        "| split | n | is_transaction | type | category | direction |",
        "|---|---|---|---|---|---|",
    ]
    for split, entry in metrics["splits"].items():
        cells = []
        for task in TASKS:
            t = entry["tasks"].get(task)
            cells.append(f"{t['accuracy']:.3f} / {t['macro_f1']:.3f}" if t else "-")
        lines.append(f"| {split} | {entry['n']} | " + " | ".join(cells) + " |")

    lines += ["", "## Gate vs rule parser (is_transaction)", "",
              "| split | model P / R | rules P / R | rules direction acc |", "|---|---|---|---|"]
    for split, entry in metrics["splits"].items():
        m = entry["tasks"]["is_transaction"]
        b = entry.get("rule_baseline")
        if b:
            lines.append(
                f"| {split} | {m['precision']:.3f} / {m['recall']:.3f} | "
                f"{b['transaction_precision']:.3f} / {b['transaction_recall']:.3f} | "
                f"{b['direction_accuracy_on_parsed']} |"
            )

    for split in TEST_SPLITS:
        entry = metrics["splits"].get(split)
        if not entry:
            continue
        lines += ["", f"## Gate thresholds on {split}", "",
                  "| threshold | precision | recall | false accepts |", "|---|---|---|---|"]
        for r in entry["gate_thresholds"]:
            lines.append(f"| {r['threshold']} | {r['precision']} | {r['recall']} | {r['false_accepts']} |")
        lines += ["", f"Decisions: `{entry['decision_counts']}`"]

    lines += ["", "## Weakest held-out templates", ""]
    entry = metrics["splits"].get("test_unseen_template")
    if entry:
        for task in TASKS:
            worst = entry["tasks"].get(task, {}).get("worst_templates", [])
            if worst:
                lines.append(f"**{task}**: " + ", ".join(
                    f"{w['template_id']} ({w['accuracy']:.2f}, n={w['n']})" for w in worst))
                lines.append("")
    path.write_text("\n".join(lines), encoding="utf-8")


if __name__ == "__main__":
    main()
