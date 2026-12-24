# Library DB Lab 4

Бібліотечна система обліку книг, читачів та видач (PostgreSQL у Supabase + FastAPI).

- `database/04_procedures_triggers_views.sql` — SQL-функції, тригери та представлення.
- `web_app/main.py` — API на FastAPI (`http://127.0.0.1:8000/docs`).

Перевірені запити: `GET /books`, `POST /loans/issue`, `GET /loans/active`, `POST /loans/12/return` (усі `200 OK`).
Примітка: `GET /readers/{reader_id}/summary` — функція в БД справна, у FastAPI є дефект серіалізації (`500`).
