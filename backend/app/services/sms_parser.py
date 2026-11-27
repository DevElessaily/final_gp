"""Turn bank / wallet SMS into structured transactions.

Offline, dependency-free heuristic parser for Arabic and English messages.

How it works
------------
1. ``normalize`` cleans the text (ASCII digits, no bidi marks, one-space gaps).
2. A "folded" copy of the same text (alef/ya/ta-marbuta variants unified) is
   used for matching. Folding is 1:1 per character, so any span found in the
   folded text can be sliced from the original to keep names as written.
3. Failures / OTPs are skipped, balance clauses are removed (and captured),
   then direction, amount, counterparty, category and confidence are derived.

Sender-specific knowledge lives in ``SenderProfile`` entries, not in the
parsing logic. Add your own banks with ``register_sender``.
"""
from __future__ import annotations

import re
from dataclasses import dataclass
from decimal import Decimal, InvalidOperation

__all__ = [
    "ParsedTransaction",
    "SenderProfile",
    "normalize",
    "parse_transaction_sms",
    "register_sender",
]

# --------------------------------------------------------------------------
# Normalisation
# --------------------------------------------------------------------------
_DIGIT_MAP = {ord(a): str(i) for i, a in enumerate("٠١٢٣٤٥٦٧٨٩")}
_DIGIT_MAP.update({ord(a): str(i) for i, a in enumerate("۰۱۲۳۴۵۶۷۸۹")})
_DIGIT_MAP.update({ord("٫"): ".", ord("٬"): ","})

# Letter variants -> one canonical form (all strictly 1:1).
_FOLD_MAP = {
    ord("أ"): "ا", ord("إ"): "ا", ord("آ"): "ا",
    ord("ى"): "ي",
    ord("ة"): "ه",
}

_INVISIBLE = re.compile("[\u200b-\u200f\u202a-\u202e\u2066-\u2069\ufeff]")


def normalize(text: str) -> str:
    """ASCII digits/separators, bidi marks removed, whitespace collapsed."""
    text = _INVISIBLE.sub("", text).translate(_DIGIT_MAP)
    return re.sub(r"\s+", " ", text).strip()


def _fold(text: str) -> str:
    return text.translate(_FOLD_MAP)


def _rx(pattern: str, flags: int = re.IGNORECASE) -> re.Pattern[str]:
    """Compile a pattern written in natural spelling; it is folded first."""
    return re.compile(_fold(pattern), flags)


# --------------------------------------------------------------------------
# Building blocks
# --------------------------------------------------------------------------
_NUM = r"([0-9][0-9,]*(?:\.[0-9]+)?)"
# Left boundary on the Latin codes stops "Avai-LE 1,200" from being an amount.
_CUR_BEFORE = r"(?:\$|(?<![A-Za-z])(?:EGP|LE|L\.E)(?![A-Za-z]))"
_CUR_AFTER = r"(?:جنيه|جم|ج\.م|(?<![A-Za-z])(?:EGP|LE|L\.E))(?!\w)"
_BAL_Q = r"(?:الحالي|المتاح|المتبقي|الجديد|الان)"

# --------------------------------------------------------------------------
# Messages that are not completed transactions
# --------------------------------------------------------------------------
_SKIP = tuple(
    _rx(p)
    for p in (
        # Failures / declines / future debits.
        r"لم يتم (?:خصم|تنفيذ|استلام)",
        r"لا يمكن إتمام العملية",
        r"حاول الاتصال",
        r"متاح الان يمكن الاتصال",
        r"\bfailed\b",
        r"\bdeclined\b",
        r"\binsufficient\b",
        r"سيتم (?:خصم|دفع|سداد|تحويل)",
        r"\bwill be (?:charged|debited|deducted)\b",
        # One-time codes. A bare "never share ..." footer is NOT enough to skip,
        # because real debit alerts often end with one.
        r"\botp\b",
        r"one[ -]time (?:password|pin|code)",
        r"verification code",
        r"كود (?:التفعيل|التحقق)",
        r"رمز التحقق",
    )
)

# --------------------------------------------------------------------------
# Direction
# --------------------------------------------------------------------------
_RECHARGE = _rx(r"تم شحن رصيد موبايلك|تم شحن\s*[0-9]|شحنت\s+(?:كارت|باقة|رصيد)")
_REFUND = _rx(
    r"\brefund(?:ed|s)?\b|\breversal\b|\breversed\b|استرداد|مسترد|تم رد مبلغ"
)

_OUTGOING = tuple(
    _rx(p)
    for p in (
        r"تم تنفيذ تحويل",
        r"تم خصم|خصم مبلغ",
        r"تم دفع|دفع مبلغ",
        r"تم سداد|سداد مبلغ",
        r"تم شراء|شراء بمبلغ",
        r"تم سحب|سحب مبلغ|سحب نقدي",
        r"تم ارسال مبلغ",
        r"\bcharged\b",
        r"\bdebited\b",
        r"\bwithdrawn\b",
        r"\bwithdrawal\b",
        r"\bpaid\b",
        r"\bpurchase\b",
        r"\bspent\b",
        r"\byou(?: have|'ve)? sent\b",
        # "We received your payment" is money leaving the customer.
        r"\bwe(?:'ve| have)? received your\b",
    )
)

_INCOMING = tuple(
    _rx(p)
    for p in (
        r"تم استقبال تحويل",
        r"تم استلام (?:مبلغ|تحويل)",
        r"تم ايداع",
        r"اضيف(?:ت)? (?:مبلغ|رصيد)",
        r"تم إضافة",
        r"\bcredited\b",
        r"\breceived\b",
        r"\bdeposited\b",
        r"\bsalary\b",
    )
)


def _first_start(patterns: tuple[re.Pattern[str], ...], text: str) -> int | None:
    starts = [m.start() for p in patterns if (m := p.search(text))]
    return min(starts) if starts else None


def _detect_direction(text: str, is_recharge: bool) -> tuple[str | None, bool]:
    """Return (db_type, ambiguous).

    Recharges and refunds are decided by dedicated rules. Otherwise, when both
    directions are mentioned, the one that appears first in the message wins
    and the result is flagged ambiguous (lower confidence).
    """
    if is_recharge:
        return "withdrawal", False
    if _REFUND.search(text):
        return "deposit", False

    out = _first_start(_OUTGOING, text)
    inc = _first_start(_INCOMING, text)

    if out is None and inc is None:
        return None, False
    if inc is None:
        return "withdrawal", False
    if out is None:
        return "deposit", False
    return ("withdrawal" if out <= inc else "deposit"), True


# --------------------------------------------------------------------------
# Amount, balance, currency
# --------------------------------------------------------------------------
_AMOUNT_RX = (
    _rx(rf"(?:استلام|ايداع|خصم|دفع|سداد|شراء|سحب|تحويل)\s*مبلغ\s*{_NUM}"),
    _rx(rf"بمبلغ\s*(?:{_CUR_BEFORE}\s*)?{_NUM}"),
    _rx(rf"تم شحن رصيد موبايلك ب\s*{_NUM}"),
    _rx(rf"تم شحن\s*{_NUM}"),
    _rx(rf"شحنت\s+(?:كارت فكة|باقة[^0-9]*|رصيد[^0-9]*)?\s*{_NUM}"),
    _rx(rf"{_NUM}\s*{_CUR_AFTER}"),
    _rx(rf"{_CUR_BEFORE}\s*{_NUM}"),
)

# Balance clauses are blanked out (same length) before the amount search, so a
# balance can never be mistaken for the amount. Bare "رصيد 500" is NOT a
# balance: "تم إضافة رصيد 500" is a deposit.
_BALANCE_RX = (
    _rx(
        r"(?:(?:your|the)\s+)?(?:(?:current|available|remaining|new|updated|account)\s+)*"
        rf"balance\s*(?:is|of|:|=)?\s*(?:{_CUR_BEFORE}\s*)?{_NUM}(?:\s*{_CUR_AFTER})?"
    ),
    _rx(
        rf"(?:ال)?رصيد(?:ك(?:\s+{_BAL_Q})?|\s+{_BAL_Q})(?:\s+(?:هو|يساوي))?\s*[:=]?\s*"
        rf"(?:{_CUR_BEFORE}\s*)?{_NUM}(?:\s*{_CUR_AFTER})?"
    ),
)

_EGP_EXPLICIT = _rx(
    r"(?<![A-Za-z])(?:EGP|LE|L\.E)(?![A-Za-z])|جنيه|ج\.م|(?<!\w)جم(?!\w)"
)


def _to_decimal(raw: str | None) -> Decimal | None:
    if not raw:
        return None
    try:
        return Decimal(raw.replace(",", ""))
    except InvalidOperation:
        return None


def _strip_balance(text: str) -> tuple[str, Decimal | None]:
    balance: Decimal | None = None

    for rx in _BALANCE_RX:
        def blank(match: re.Match[str]) -> str:
            nonlocal balance
            if balance is None:
                balance = _to_decimal(match.group(1))
            return " " * len(match.group(0))

        text = rx.sub(blank, text)

    return text, balance


def _find_amount(text: str) -> Decimal | None:
    for rx in _AMOUNT_RX:
        for match in rx.finditer(text):
            amount = _to_decimal(match.group(1))
            if amount is not None and amount > 0:
                return amount
    return None


def _find_currency(text: str) -> tuple[str, bool]:
    """Return (ISO code, explicitly stated?). Defaults to EGP."""
    lower = text.lower()

    if "$" in text or re.search(r"\busd\b", lower) or "دولار" in text:
        return "USD", True
    if "ريال" in text or re.search(r"\bsar\b", lower):
        return "SAR", True
    if "درهم" in text or re.search(r"\baed\b", lower):
        return "AED", True
    if "€" in text or re.search(r"\beur\b", lower):
        return "EUR", True
    if _EGP_EXPLICIT.search(text):
        return "EGP", True

    return "EGP", False


# --------------------------------------------------------------------------
# Counterparty (merchant / person), account, reference
# --------------------------------------------------------------------------
# Lazy name that stops at a connector word, a time/date, punctuation or the end.
_NAME = (
    r"(.+?)(?="
    r"\s+(?:في|بتاريخ|يوم|رقم|عبر|بمبلغ|بواسطة)(?!\w)"
    r"|\s+على\s+رقم"
    r"|\s+(?:on|at|ref|via|using|for)(?!\w)"
    r"|\s+\d{1,2}[:/]\d{1,2}"
    r"|[.،;,]"
    r"|\s*$)"
)

_REGISTERED_NAME = _rx(r"(?<!\w)المسجل\s+باسم\s+" + _NAME)

# Outgoing: the counterparty follows "to / at / إلى / لدى"; "من" is last because
# in outgoing messages it normally introduces YOUR OWN account.
_PREP_OUT = tuple(
    _rx(p + _NAME)
    for p in (
        r"(?<!\w)الى\s+",
        r"\bto\s+",
        r"\bat\s+",
        r"(?<!\w)لدى\s+",
        r"(?<!\w)من\s+",
        r"\bfrom\s+",
    )
)
_PREP_IN = tuple(
    _rx(p + _NAME)
    for p in (r"(?<!\w)من\s+", r"\bfrom\s+", r"\bby\s+")
)

# Candidates that describe the user's own account or are not names at all.
_NOT_A_NAME = _rx(
    r"^(?:حساب|بطاق|كارت|رصيد|محفظ|خلال|الساعة|اليوم"
    r"|your\b|my\b|account\b|acct\b|card\b|wallet\b|balance\b)"
)


def _clean_name(value: str) -> str | None:
    name = re.sub(r"\s+", " ", value).strip(" .،,;:-*")
    name = re.sub(r"^(?:رقم|number|no\.?)\s+", "", name, flags=re.IGNORECASE)

    if not name or len(name) > 60 or _NOT_A_NAME.match(_fold(name)):
        return None

    if not re.search(r"[^\W\d_]", name):
        # No letters: accept only a plausible phone number, never a time/date.
        digits = re.sub(r"\D", "", name)
        if len(digits) < 8 or re.search(r"[:/]", name):
            return None

    return name


def _find_merchant(display: str, text: str, db_type: str) -> str | None:
    match = _REGISTERED_NAME.search(text)
    if match:
        name = _clean_name(display[match.start(1):match.end(1)])
        if name:
            return name

    patterns = _PREP_OUT if db_type == "withdrawal" else _PREP_IN
    for pattern in patterns:
        for match in pattern.finditer(text):
            name = _clean_name(display[match.start(1):match.end(1)])
            if name:
                return name

    return None


_ACCOUNT = _rx(
    r"(?:(?:حساب|بطاق|كارت)\w*|\baccount|\bacct|\bcard)"
    r"(?:\s*(?:رقم|no\.?|number|ending(?:\s+in)?))?"
    r"\s*[:#]?\s*[*xX.\-]*\s*(\d{4,})"
)

_REFERENCE = _rx(
    r"(?:رقم المعاملة|رقم العملية|رقم المرجع|trx\s*id|transaction\s*id"
    r"|\bref(?:erence)?(?:\s*(?:no|number|id))?\.?)"
    r"\s*[:#]?\s*([A-Za-z0-9]{4,})"
)


def _find_account_last4(text: str) -> str | None:
    match = _ACCOUNT.search(text)
    return re.sub(r"\D", "", match.group(1))[-4:] if match else None


def _find_reference(text: str) -> str | None:
    match = _REFERENCE.search(text)
    return match.group(1) if match else None


# --------------------------------------------------------------------------
# Category
# --------------------------------------------------------------------------
_ARABIC_PREFIX = r"(?:وال|بال|لل|ال|و|ب|ل|ف)?"
_ARABIC_SUFFIX = r"(?:ات|ين|ون|ك|كم|ها|هم|ه)?"


def _keyword_rx(words: tuple[str, ...]) -> re.Pattern[str]:
    """Whole-word matching, so 'مول' does not hit 'المحمول' or 'noon' 'afternoon'."""
    parts = []
    for word in words:
        escaped = re.escape(_fold(word))
        if re.search(r"[A-Za-z]", word):
            parts.append(rf"(?<![A-Za-z0-9]){escaped}s?(?![A-Za-z0-9])")
        else:
            parts.append(
                rf"(?<!\w){_ARABIC_PREFIX}{escaped}{_ARABIC_SUFFIX}(?!\w)"
            )
    return re.compile("|".join(parts), re.IGNORECASE)


# Provider names (vodafone, orange, ...) are deliberately NOT bill keywords:
# a Vodafone Cash transfer is not a bill. Recharges have their own rule.
_CATEGORY_RX: tuple[tuple[str, re.Pattern[str]], ...] = tuple(
    (name, _keyword_rx(words))
    for name, words in (
        ("Bills", ("recharge", "bill", "باقة", "باقات", "فكة", "فاتورة",
                   "كهرباء", "غاز", "مياه", "انترنت")),
        ("Food", ("restaurant", "cafe", "coffee", "food", "pizza", "burger",
                  "starbucks", "talabat", "مطعم", "كافيه", "بازوكا", "دشكا",
                  "طلبات")),
        ("Groceries", ("supermarket", "grocery", "hypermarket", "carrefour",
                       "spinneys", "سوبرماركت", "هايبر", "كارفور")),
        ("Transport", ("uber", "careem", "taxi", "fuel", "petrol",
                       "بنزين", "مترو", "تاكسي")),
        ("Shopping", ("amazon", "noon", "shop", "store", "mall", "jumia",
                      "مول", "امازون")),
        ("Health", ("pharmacy", "hospital", "clinic",
                    "صيدلية", "مستشفى", "عيادة")),
        ("Entertainment", ("netflix", "cinema", "spotify", "shahid",
                           "ترفيه", "سينما")),
        ("Cash", ("atm", "صراف", "سحب نقدي", "cash withdrawal")),
    )
)
_WITHDRAWAL_ONLY = {"Cash"}

_SALARY = _rx(r"\bsalary\b|\bpayroll\b|راتب|مرتب")
_TRANSFER = _rx(r"تحويل|\btransfer(?:red)?\b|instapay|انستا\s?باي")
_RECEIVED_AR = _rx(r"استلام مبلغ|استقبال")


def _category(
    text: str,
    db_type: str,
    merchant: str | None,
    is_recharge: bool,
    is_refund: bool,
) -> str:
    if is_recharge:
        return "Bills"
    if is_refund:
        return "Refund"

    deposit = db_type == "deposit"

    if deposit and _SALARY.search(text):
        return "Salary"
    if _TRANSFER.search(text) or (deposit and _RECEIVED_AR.search(text)):
        return "Transfer"

    # Counterparty first (most specific), then the whole message.
    for haystack in (_fold(merchant or ""), text):
        if not haystack.strip():
            continue
        for name, rx in _CATEGORY_RX:
            if name in _WITHDRAWAL_ONLY and deposit:
                continue
            if rx.search(haystack):
                return name

    return "Other"


def _description(
    db_type: str,
    category: str,
    merchant: str | None,
    is_recharge: bool,
) -> str:
    outgoing = db_type == "withdrawal"

    if is_recharge:
        return "Mobile recharge"
    if category == "Refund":
        return f"Refund from {merchant}" if merchant else "Refund"
    if category == "Salary":
        return "Salary"
    if category == "Transfer":
        if outgoing:
            return f"Transfer to {merchant}" if merchant else "Outgoing transfer"
        return f"Transfer from {merchant}" if merchant else "Incoming transfer"
    if outgoing:
        return f"Payment to {merchant}" if merchant else "Payment"
    return f"Deposit from {merchant}" if merchant else "Deposit"


# --------------------------------------------------------------------------
# Sender profiles (data, not logic)
# --------------------------------------------------------------------------
@dataclass(frozen=True)
class SenderProfile:
    """Describes a known SMS sender.

    aliases:  compared against the sender id with punctuation and case removed
              ("VF-Cash" -> "vfcash"); the sender must START with the alias.
    provider: shown as the merchant for mobile recharges from this sender.
    """

    name: str
    aliases: tuple[str, ...]
    provider: str | None = None


_SENDER_PROFILES: list[SenderProfile] = [
    SenderProfile("Banque du Caire", ("bdc",)),
    SenderProfile("Vodafone Cash", ("vfcash", "vodafonecash"), provider="Vodafone"),
    SenderProfile("Vodafone", ("vodafone", "vfstore"), provider="Vodafone"),
]


def register_sender(profile: SenderProfile) -> None:
    _SENDER_PROFILES.append(profile)


def _sender_key(value: str) -> str:
    return re.sub(r"[^a-z0-9]", "", value.lower())


def _sender_profile(sender: str) -> SenderProfile | None:
    key = _sender_key(sender)
    best: SenderProfile | None = None
    best_len = 0

    for profile in _SENDER_PROFILES:
        for alias in profile.aliases:
            alias_key = _sender_key(alias)
            if alias_key and key.startswith(alias_key) and len(alias_key) > best_len:
                best, best_len = profile, len(alias_key)

    return best


# --------------------------------------------------------------------------
# Public API
# --------------------------------------------------------------------------
@dataclass(frozen=True)
class ParsedTransaction:
    """A transaction detected inside an SMS."""

    amount: Decimal
    currency: str
    db_type: str  # "withdrawal" or "deposit"
    category: str
    description: str
    merchant: str | None = None
    reference: str | None = None
    confidence: float = 0.0
    balance: Decimal | None = None       # balance after the transaction, if stated
    account_last4: str | None = None     # last 4 digits of the account/card
    ambiguous: bool = False              # both directions were mentioned


def _confidence(
    *,
    ambiguous: bool,
    currency_explicit: bool,
    has_merchant: bool,
    has_reference: bool,
    known_sender: bool,
) -> float:
    """Score how much of the message was positively understood (0..1)."""
    score = 0.40
    score += 0.0 if ambiguous else 0.20
    score += 0.15 if currency_explicit else 0.0
    score += 0.10 if has_merchant else 0.0
    score += 0.05 if has_reference else 0.0
    score += 0.10 if known_sender else 0.0
    return round(min(score, 1.0), 2)


def parse_transaction_sms(
    sender: str,
    message: str,
) -> ParsedTransaction | None:
    """Parse a bank/wallet SMS into a transaction, or return None.

    Returns None for messages that do not describe a completed money movement,
    including marketing, OTPs, balance notifications, and failed payments.
    """
    display = normalize(message)
    if not display:
        return None

    text = _fold(display)

    if any(rx.search(text) for rx in _SKIP):
        return None

    text, balance = _strip_balance(text)

    is_recharge = bool(_RECHARGE.search(text))
    is_refund = not is_recharge and bool(_REFUND.search(text))

    db_type, ambiguous = _detect_direction(text, is_recharge)
    if db_type is None:
        return None

    amount = _find_amount(text)
    if amount is None:
        return None

    currency, currency_explicit = _find_currency(text)
    profile = _sender_profile(sender)

    merchant = _find_merchant(display, text, db_type)
    if is_recharge and profile and profile.provider:
        merchant = profile.provider

    reference = _find_reference(text)
    category = _category(text, db_type, merchant, is_recharge, is_refund)

    return ParsedTransaction(
        amount=amount,
        currency=currency,
        db_type=db_type,
        category=category,
        description=_description(db_type, category, merchant, is_recharge)[:255],
        merchant=merchant[:255] if merchant else None,
        reference=reference[:100] if reference else None,
        confidence=_confidence(
            ambiguous=ambiguous,
            currency_explicit=currency_explicit,
            has_merchant=merchant is not None,
            has_reference=reference is not None,
            known_sender=profile is not None,
        ),
        balance=balance,
        account_last4=_find_account_last4(text),
        ambiguous=ambiguous,
    )