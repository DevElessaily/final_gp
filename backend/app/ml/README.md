# SMS machine learning

This module classifies Egyptian bank and wallet SMS in Arabic and English. It
contains a generated dataset, reproducible training code, saved model artifacts,
and the evaluation report. The dataset is mostly synthetic; its held-out scores
do not establish real-world accuracy.

## Install

From the repository root, install `requirements.txt`. The ML pipeline uses
scikit-learn, NumPy, and joblib in addition to the backend dependencies.

## Train

Run from the repository root:

```powershell
python backend/app/ml/train_sms_models.py
```

By default this reads `backend/app/ml/data/` and writes the vectorizer, four
classifiers, configuration, metrics, and report beside the training script.
Override `--data`, `--real`, and `--out` to use another dataset or output
directory. To regenerate the synthetic corpus:

```powershell
python backend/app/ml/generate_sms_dataset.py --seed 42
```

The training script groups cross-validation by message template. It fits on the
training and validation splits and reports results separately for unseen
templates, unseen merchants, and the small real-message sample.

## Use in backend code

```python
from app.services.sms_classification import classify_sms

prediction = classify_sms("CIB", "Your message text")
print(prediction.decision, prediction.p_transaction, prediction.category)
```

Decisions are `accept`, `review`, and `ignore`, based on thresholds saved in
`config.json`. Use the existing `app.services.sms_parser.parse_transaction_sms`
for structured amount and merchant extraction. The ML model is a classifier,
not an entity extractor.
