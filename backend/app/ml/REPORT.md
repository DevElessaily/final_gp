# SMS model report

Chosen C: `{'is_transaction': 30.0, 'type': 3.0, 'category': 3.0, 'direction': 3.0}`  |  sender used: `True`  |  accept >= 0.99, ignore < 0.4

## Accuracy / macro-F1 by split

| split | n | is_transaction | type | category | direction |
|---|---|---|---|---|---|
| test_unseen_template | 2919 | 0.872 / 0.808 | 0.812 / 0.583 | 0.876 / 0.882 | 0.880 / 0.772 |
| test_unseen_merchant | 1282 | 1.000 / 1.000 | 1.000 / 1.000 | 0.601 / 0.608 | 1.000 / 1.000 |
| real_test | 2 | 1.000 / 1.000 | 1.000 / 1.000 | 1.000 / 1.000 | 1.000 / 1.000 |

## Gate vs rule parser (is_transaction)

| split | model P / R | rules P / R | rules direction acc |
|---|---|---|---|
| test_unseen_template | 0.852 / 0.998 | 1.000 / 0.770 | 1.0 |
| test_unseen_merchant | 1.000 / 1.000 | 0.974 / 0.790 | 1.0 |
| real_test | 1.000 / 1.000 | 1.000 / 1.000 | 1.0 |

## Gate thresholds on test_unseen_template

| threshold | precision | recall | false accepts |
|---|---|---|---|
| 0.5 | 0.852 | 0.9976 | 368 |
| 0.7 | 0.8639 | 0.9506 | 318 |
| 0.8 | 0.868 | 0.8517 | 275 |
| 0.9 | 0.8776 | 0.7665 | 227 |
| 0.95 | 0.908 | 0.7293 | 157 |
| 0.99 | 0.996 | 0.5829 | 5 |

Decisions: `{'accept': 1243, 'review': 1270, 'ignore': 406}`

## Gate thresholds on test_unseen_merchant

| threshold | precision | recall | false accepts |
|---|---|---|---|
| 0.5 | 1.0 | 1.0 | 0 |
| 0.7 | 1.0 | 1.0 | 0 |
| 0.8 | 1.0 | 1.0 | 0 |
| 0.9 | 1.0 | 1.0 | 0 |
| 0.95 | 1.0 | 1.0 | 0 |
| 0.99 | 1.0 | 0.9896 | 0 |

Decisions: `{'accept': 1138, 'review': 12, 'ignore': 132}`

## Weakest held-out templates

**is_transaction**: billrem_ar_1 (0.00, n=124), bal_en_2 (0.04, n=113), dec_ar_2 (0.20, n=114), promo_ar_discount (0.42, n=78)

**type**: billrem_ar_1 (0.00, n=124), promo_ar_discount (0.00, n=78), nbe_credit_ar (0.00, n=97), sec_en_pwd (0.00, n=117), info_en_stmt (0.00, n=20), dec_ar_2 (0.24, n=114), bal_en_2 (0.81, n=113), bm_instapay_in_ar (0.92, n=64)

**category**: nbe_credit_ar (0.00, n=97), qnb_purchase_ar (0.85, n=455), bm_fee_ar (0.85, n=131), nbe_purchase_ar (0.90, n=473), bm_ecom_en (0.92, n=366)

**direction**: bm_salary_en (0.00, n=93), nbe_credit_ar (0.00, n=97), bm_instapay_in_ar (0.00, n=64)
