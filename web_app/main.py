import os
from fastapi import FastAPI, HTTPException
from pydantic import BaseModel
import psycopg
from psycopg.rows import dict_row
from dotenv import load_dotenv

load_dotenv()

DATABASE_URL = os.getenv("DATABASE_URL")
if not DATABASE_URL:
    raise RuntimeError("DATABASE_URL is not set")

app = FastAPI(title="Electronic Library API")


def get_conn():
    return psycopg.connect(DATABASE_URL, row_factory=dict_row)


class IssueLoanRequest(BaseModel):
    book_id: int
    reader_id: int
    days: int = 14


@app.get("/books")
def list_books():
    with get_conn() as conn:
        rows = conn.execute("SELECT * FROM books_catalog_view ORDER BY book_id").fetchall()
    return rows


@app.get("/loans/active")
def active_loans():
    with get_conn() as conn:
        rows = conn.execute("SELECT * FROM active_loans_view ORDER BY loan_id").fetchall()
    return rows


@app.get("/readers/{reader_id}/summary")
def reader_summary(reader_id: int):
    with get_conn() as conn:
        row = conn.execute(
            "SELECT * FROM get_reader_summary(%s)", (reader_id,)
        ).fetchone()
    if not row:
        raise HTTPException(status_code=404, detail="Reader not found")
    return row


@app.post("/loans/issue")
def issue_loan(payload: IssueLoanRequest):
    try:
        with get_conn() as conn:
            row = conn.execute(
                "SELECT issue_book_loan(%s, %s, %s) AS loan_id",
                (payload.book_id, payload.reader_id, payload.days),
            ).fetchone()
            conn.commit()
        return {"loan_id": row["loan_id"]}
    except Exception as exc:
        raise HTTPException(status_code=400, detail=str(exc))


@app.post("/loans/{loan_id}/return")
def return_loan(loan_id: int):
    try:
        with get_conn() as conn:
            conn.execute("SELECT return_book_loan(%s)", (loan_id,))
            conn.commit()
        return {"status": "returned", "loan_id": loan_id}
    except Exception as exc:
        raise HTTPException(status_code=400, detail=str(exc))
