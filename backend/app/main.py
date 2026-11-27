from dataclasses import asdict
import os
import re
import sqlite3
from datetime import datetime, timezone
from pathlib import Path

import httpx
from dotenv import load_dotenv
from fastapi import FastAPI, HTTPException, Request
from pydantic import BaseModel, Field

from app.services.sms_parser import parse_transaction_sms
from app.services.sms_classification import classify_sms


load_dotenv(Path(__file__).resolve().parents[1] / ".env")

app = FastAPI(title="SMS Transaction Parser")
_MAX_AUDIO_BYTES = 25 * 1024 * 1024
_DB_PATH = Path(__file__).resolve().parents[1] / "financial_coach.db"


def _db():
    conn = sqlite3.connect(_DB_PATH)
    conn.row_factory = sqlite3.Row
    return conn


def _init_db():
    with _db() as conn:
        conn.execute(
            """
            CREATE TABLE IF NOT EXISTS manual_transactions (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                amount TEXT NOT NULL,
                currency TEXT NOT NULL DEFAULT 'EGP',
                direction TEXT NOT NULL,
                category TEXT NOT NULL DEFAULT 'Other',
                description TEXT,
                merchant TEXT,
                account TEXT,
                hint TEXT,
                date TEXT NOT NULL,
                source TEXT NOT NULL DEFAULT 'manual',
                created_at TEXT NOT NULL
            )
            """
        )
        for col in ("account TEXT", "hint TEXT"):
            try:
                conn.execute(f"ALTER TABLE manual_transactions ADD COLUMN {col}")
            except Exception:
                pass


_init_db()


class SmsRequest(BaseModel):
    sender: str = Field(min_length=1, max_length=200)
    text: str = Field(min_length=1, max_length=6000)


@app.get("/health")
def health():
    return {"status": "ok"}


@app.post("/api/sms/parse")
def parse_sms(request: SmsRequest):
    parsed = parse_transaction_sms(request.sender, request.text)
    prediction = classify_sms(request.sender, request.text)

    transaction = None
    if parsed is not None:
        transaction = {
            "amount": str(parsed.amount),
            "currency": parsed.currency,
            "direction": parsed.db_type,
            "category": parsed.category,
            "description": parsed.description,
            "merchant": parsed.merchant,
            "reference": parsed.reference,
            "confidence": parsed.confidence,
            "balance": str(parsed.balance) if parsed.balance is not None else None,
            "account_last4": parsed.account_last4,
            "ambiguous": parsed.ambiguous,
        }

    return {
        "classification": asdict(prediction),
        "transaction": transaction,
    }


@app.post("/api/voice/transcribe")
async def transcribe_voice(request: Request):
    api_key = os.getenv("OPENAI_API_KEY", "").strip()
    if not api_key:
        raise HTTPException(
            status_code=503,
            detail="Online transcription is not configured on the server.",
        )

    audio = await request.body()
    if not audio:
        raise HTTPException(status_code=400, detail="No audio was received.")
    if len(audio) > _MAX_AUDIO_BYTES:
        raise HTTPException(status_code=413, detail="Audio must be under 25 MB.")

    try:
        async with httpx.AsyncClient(timeout=120) as client:
            response = await client.post(
                "https://api.openai.com/v1/audio/transcriptions",
                headers={"Authorization": f"Bearer {api_key}"},
                files={"file": ("voice.wav", audio, "audio/wav")},
                data={
                    "model": "gpt-4o-mini-transcribe",
                    "prompt": (
                        "Transcribe the original speech in Arabic or English. "
                        "Preserve both languages if the speaker switches. "
                        "Do not translate."
                    ),
                    "response_format": "json",
                },
            )
    except httpx.HTTPError as error:
        raise HTTPException(
            status_code=502,
            detail=f"Could not reach OpenAI transcription service: {error}",
        ) from error

    if response.is_error:
        detail = f"OpenAI transcription request failed (HTTP {response.status_code})."
        try:
            payload = response.json()
            err = payload.get("error") if isinstance(payload, dict) else None
            if isinstance(err, dict) and err.get("message"):
                detail = f"{detail} {err['message']}"
            elif isinstance(payload, dict) and payload.get("message"):
                detail = f"{detail} {payload['message']}"
            else:
                body = response.text.strip()
                if body:
                    detail = f"{detail} {body[:500]}"
        except Exception:
            body = response.text.strip()
            if body:
                detail = f"{detail} {body[:500]}"
        raise HTTPException(status_code=502, detail=detail)

    try:
        result = response.json()
    except Exception as error:
        raise HTTPException(
            status_code=502,
            detail="OpenAI transcription returned an invalid JSON response.",
        ) from error

    text = result.get("text", "") if isinstance(result, dict) else ""
    return {"text": text if isinstance(text, str) else str(text)}


class ManualTransactionRequest(BaseModel):
    amount: float = Field(gt=0)
    currency: str = Field(default="EGP", min_length=1, max_length=10)
    direction: str = Field(default="expense", min_length=1, max_length=20)
    category: str = Field(default="Other", min_length=1, max_length=100)
    account: str | None = Field(default=None, max_length=100)
    description: str | None = Field(default=None, max_length=255)
    hint: str | None = Field(default=None, max_length=255)
    merchant: str | None = Field(default=None, max_length=255)
    date: str | None = None


def _tx_row(row):
    keys = set(row.keys())
    return {
        "id": row["id"],
        "amount": str(row["amount"]),
        "currency": row["currency"],
        "type": row["direction"],
        "direction": row["direction"],
        "category": row["category"],
        "description": row["description"],
        "merchant": row["merchant"],
        "account": row["account"] if "account" in keys else None,
        "hint": row["hint"] if "hint" in keys else None,
        "date": row["date"],
        "source": row["source"],
    }


@app.post("/api/transactions")
def create_manual_transaction(payload: ManualTransactionRequest):
    direction = payload.direction.lower().strip()
    if direction not in {"income", "expense", "transfer", "debit", "credit", "deposit", "withdrawal"}:
        raise HTTPException(status_code=400, detail="Invalid direction/type.")
    direction_map = {
        "debit": "expense", "withdrawal": "expense",
        "credit": "income", "deposit": "income",
    }
    direction = direction_map.get(direction, direction)
    dt = payload.date or datetime.now(timezone.utc).isoformat()
    now = datetime.now(timezone.utc).isoformat()
    with _db() as conn:
        cur = conn.execute(
            """
            INSERT INTO manual_transactions (amount,currency,direction,category,description,merchant,account,hint,date,source,created_at)
            VALUES (?,?,?,?,?,?,?,?,?,?,?)
            """,
            (
                str(payload.amount),
                payload.currency,
                direction,
                payload.category.strip() or "Other",
                payload.description,
                payload.merchant,
                payload.account,
                payload.hint,
                dt,
                "manual",
                now,
            ),
        )
        row = conn.execute("SELECT * FROM manual_transactions WHERE id = ?", (cur.lastrowid,)).fetchone()
    return {"status": "created", "transaction": _tx_row(row)}


@app.get("/api/transactions")
def list_manual_transactions(limit: int = 50):
    limit = max(1, min(limit, 200))
    with _db() as conn:
        rows = conn.execute(
            "SELECT * FROM manual_transactions ORDER BY datetime(date) DESC, id DESC LIMIT ?",
            (limit,),
        ).fetchall()
    return [_tx_row(r) for r in rows]


@app.delete("/api/transactions/{transaction_id}")
def delete_manual_transaction(transaction_id: int):
    with _db() as conn:
        cur = conn.execute("DELETE FROM manual_transactions WHERE id = ?", (transaction_id,))
        if cur.rowcount == 0:
            raise HTTPException(status_code=404, detail="Transaction not found")
    return {"status": "deleted", "id": transaction_id}


class ParseTextRequest(BaseModel):
    text: str = Field(min_length=1, max_length=6000)
    sender: str = Field(default="VOICE", max_length=200)


_VOICE_CATEGORIES = [
    ("Bills", ["bill", "recharge", "electric", "gas", "water", "internet", "فاتورة", "شحن", "كهرباء", "غاز", "مياه", "انترنت", "باقة"]),
    ("Food", ["food", "restaurant", "cafe", "coffee", "lunch", "dinner", "breakfast", "pizza", "burger", "مطعم", "كافيه", "قهوة", "غدا", "عشا", "فطار", "أكل", "اكل"]),
    ("Groceries", ["grocery", "supermarket", "market", "carrefour", "سوبرماركت", "هايبر", "ماركت", "بقالة", "كارفور"]),
    ("Transport", ["uber", "careem", "taxi", "bus", "metro", "fuel", "petrol", "gasoline", "مواصلات", "تاكسي", "اوبر", "كريم", "مترو", "بنزين", "وقود"]),
    ("Shopping", ["shop", "store", "mall", "amazon", "noon", "clothes", "تسوق", "مول", "امازون", "نون", "ملابس", "شراء"]),
    ("Health", ["pharmacy", "hospital", "clinic", "doctor", "medicine", "صيدلية", "مستشفى", "عيادة", "دكتور", "دواء"]),
    ("Entertainment", ["cinema", "movie", "netflix", "game", "spotify", "سينما", "فيلم", "لعبة", "ترفيه"]),
    ("Salary", ["salary", "payroll", "راتب", "مرتب"]),
    ("Transfer", ["transfer", "sent", "received transfer", "تحويل", "حولت", "استلمت تحويل"]),
]

_INCOME_WORDS = ["received", "income", "salary", "deposit", "credited", "استلمت", "قبضت", "راتب", "ايداع", "دخل"]
_EXPENSE_WORDS = ["spent", "paid", "bought", "pay", "purchase", "expense", "debited", "اشتريت", "دفعت", "صرفت", "خصم", "مصروف"]


def _parse_freeform_text(text: str):
    raw = text.strip()
    lower = raw.lower()
    amount = None
    m = re.search(r"(\d+(?:[.,]\d+)?)", raw.replace(",", ""))
    if m:
        try:
            amount = float(m.group(1))
        except Exception:
            amount = None

    currency = "EGP"
    if re.search(r"\b(usd|dollar|\$)\b", lower) or "دولار" in raw:
        currency = "USD"
    elif re.search(r"\b(sar|riyal)\b", lower) or "ريال" in raw:
        currency = "SAR"
    elif re.search(r"\b(aed|dirham)\b", lower) or "درهم" in raw:
        currency = "AED"
    elif re.search(r"\b(eur|euro|€)\b", lower):
        currency = "EUR"

    direction = "expense"
    if any(w.lower() in lower or w in raw for w in _INCOME_WORDS):
        direction = "income"
    if any(w.lower() in lower or w in raw for w in _EXPENSE_WORDS):
        direction = "expense"

    category = "Other"
    for name, words in _VOICE_CATEGORIES:
        if any(w.lower() in lower or w in raw for w in words):
            category = name
            break
    if category == "Salary":
        direction = "income"

    return {
        "amount": str(amount) if amount is not None else None,
        "currency": currency,
        "direction": direction,
        "db_type": direction,
        "category": category,
        "description": raw[:255],
        "merchant": None,
        "reference": None,
        "confidence": 0.55 if amount is not None else 0.25,
        "source": "voice_text",
    }


@app.post("/api/transactions/parse-text")
def parse_text_transaction(payload: ParseTextRequest):
    # Try SMS/bank parser first (handles pasted bank messages too).
    parsed = parse_transaction_sms(payload.sender, payload.text)
    if parsed is not None:
        tx = {
            "amount": str(parsed.amount),
            "currency": parsed.currency,
            "direction": parsed.db_type,
            "db_type": parsed.db_type,
            "category": parsed.category,
            "description": parsed.description,
            "merchant": parsed.merchant,
            "reference": parsed.reference,
            "confidence": parsed.confidence,
            "balance": str(parsed.balance) if parsed.balance is not None else None,
            "account_last4": parsed.account_last4,
            "ambiguous": parsed.ambiguous,
            "source": "sms_parser",
        }
        return {"status": "parsed", "transaction": tx}

    tx = _parse_freeform_text(payload.text)
    return {"status": "parsed", "transaction": tx}
