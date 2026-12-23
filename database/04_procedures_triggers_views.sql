CREATE TABLE IF NOT EXISTS loan_audit_log (
    audit_id SERIAL PRIMARY KEY,
    loan_id INTEGER,
    book_id INTEGER,
    reader_id INTEGER,
    action VARCHAR(30) NOT NULL,
    changed_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE OR REPLACE FUNCTION get_reader_summary(p_reader_id INTEGER)
RETURNS TABLE (
    reader_id INTEGER,
    full_name VARCHAR,
    status VARCHAR,
    total_loans BIGINT,
    active_loans BIGINT
) AS $$
BEGIN
    RETURN QUERY
    SELECT
        r.reader_id,
        r.full_name,
        r.status,
        COUNT(l.loan_id) AS total_loans,
        COUNT(l.loan_id) FILTER (WHERE l.return_date IS NULL) AS active_loans
    FROM readers r
    LEFT JOIN loans l ON l.reader_id = r.reader_id
    WHERE r.reader_id = p_reader_id
    GROUP BY r.reader_id, r.full_name, r.status;
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE FUNCTION issue_book_loan(
    p_book_id INTEGER,
    p_reader_id INTEGER,
    p_days INTEGER DEFAULT 14
) RETURNS INTEGER AS $$
DECLARE
    v_status VARCHAR;
    v_available INTEGER;
    v_loan_id INTEGER;
BEGIN
    SELECT status INTO v_status FROM readers WHERE reader_id = p_reader_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Читача % не знайдено', p_reader_id;
    END IF;
    IF v_status <> 'Active' THEN
        RAISE EXCEPTION 'Читач має статус %', v_status;
    END IF;

    SELECT available_copies INTO v_available
    FROM books WHERE book_id = p_book_id FOR UPDATE;
    IF NOT FOUND OR v_available <= 0 THEN
        RAISE EXCEPTION 'Немає вільних примірників книги %', p_book_id;
    END IF;

    INSERT INTO loans (book_id, reader_id, due_date)
    VALUES (p_book_id, p_reader_id, CURRENT_DATE + p_days)
    RETURNING loan_id INTO v_loan_id;

    UPDATE books
    SET available_copies = available_copies - 1
    WHERE book_id = p_book_id;

    RETURN v_loan_id;
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE FUNCTION return_book_loan(p_loan_id INTEGER)
RETURNS VOID AS $$
DECLARE
    v_book_id INTEGER;
    v_returned DATE;
BEGIN
    SELECT book_id, return_date INTO v_book_id, v_returned
    FROM loans WHERE loan_id = p_loan_id FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Видачу % не знайдено', p_loan_id;
    END IF;
    IF v_returned IS NOT NULL THEN
        RAISE EXCEPTION 'Книгу за видачею % уже повернуто', p_loan_id;
    END IF;

    UPDATE loans SET return_date = CURRENT_DATE WHERE loan_id = p_loan_id;
    UPDATE books SET available_copies = available_copies + 1 WHERE book_id = v_book_id;
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE FUNCTION log_loan_changes()
RETURNS TRIGGER AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        INSERT INTO loan_audit_log (loan_id, book_id, reader_id, action)
        VALUES (NEW.loan_id, NEW.book_id, NEW.reader_id, 'ISSUED');
        RETURN NEW;
    ELSIF TG_OP = 'UPDATE' AND OLD.return_date IS NULL AND NEW.return_date IS NOT NULL THEN
        INSERT INTO loan_audit_log (loan_id, book_id, reader_id, action)
        VALUES (NEW.loan_id, NEW.book_id, NEW.reader_id, 'RETURNED');
        RETURN NEW;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_loans_audit ON loans;
CREATE TRIGGER trg_loans_audit
AFTER INSERT OR UPDATE ON loans
FOR EACH ROW EXECUTE FUNCTION log_loan_changes();

CREATE OR REPLACE FUNCTION check_book_copies_consistency()
RETURNS TRIGGER AS $$
BEGIN
    IF NEW.available_copies < 0 OR NEW.available_copies > NEW.total_copies THEN
        RAISE EXCEPTION 'Некоректна кількість доступних примірників';
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_books_copies_check ON books;
CREATE TRIGGER trg_books_copies_check
BEFORE INSERT OR UPDATE ON books
FOR EACH ROW EXECUTE FUNCTION check_book_copies_consistency();

CREATE OR REPLACE VIEW books_catalog_view AS
SELECT
    b.book_id,
    b.isbn,
    b.title,
    b.publication_year,
    a.first_name || ' ' || a.last_name AS author_name,
    b.available_copies,
    b.total_copies
FROM books b
JOIN authors a ON a.author_id = b.author_id;

CREATE OR REPLACE VIEW active_loans_view AS
SELECT
    l.loan_id,
    r.full_name AS reader_name,
    r.card_number,
    b.title AS book_title,
    l.loan_date,
    l.due_date,
    (CURRENT_DATE > l.due_date) AS is_overdue
FROM loans l
JOIN readers r ON r.reader_id = l.reader_id
JOIN books b ON b.book_id = l.book_id
WHERE l.return_date IS NULL;
