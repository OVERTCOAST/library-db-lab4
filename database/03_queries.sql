-- 1. Простий запит з фільтрацією та сортуванням
SELECT book_id, title, publication_year, available_copies
FROM books
WHERE available_copies > 0
ORDER BY publication_year DESC;

-- 2. JOIN: активні видачі з читачами, книгами та авторами
SELECT l.loan_id, r.full_name AS reader, b.title, a.last_name AS author, l.due_date
FROM loans l
JOIN readers r ON r.reader_id = l.reader_id
JOIN books b ON b.book_id = l.book_id
JOIN authors a ON a.author_id = b.author_id
WHERE l.return_date IS NULL;

-- 3. Агрегація: кількість видач по авторах
SELECT a.last_name, COUNT(l.loan_id) AS loans_count
FROM authors a
LEFT JOIN books b ON b.author_id = a.author_id
LEFT JOIN loans l ON l.book_id = b.book_id
GROUP BY a.author_id, a.last_name
ORDER BY loans_count DESC;

-- 4. Підзапит: книги, які видавалися частіше за середнє
SELECT b.book_id, b.title
FROM books b
WHERE (
    SELECT COUNT(*) FROM loans l WHERE l.book_id = b.book_id
) > (
    SELECT AVG(cnt) FROM (
        SELECT COUNT(*) AS cnt FROM loans GROUP BY book_id
    ) sub
);

-- 5. Багато-до-багатьох: книги з переліком жанрів
SELECT b.title, STRING_AGG(g.name, ', ' ORDER BY g.name) AS genres
FROM books b
JOIN book_genres bg ON bg.book_id = b.book_id
JOIN genres g ON g.genre_id = bg.genre_id
GROUP BY b.book_id, b.title;
