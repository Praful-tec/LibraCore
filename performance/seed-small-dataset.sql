-- DBA-only seed for a fresh, isolated local JMeter staging database.
-- Creates 100 books total: 10 overdue-loan books, 10 borrow targets, and 80 catalogue books.
USE library_management_staging;

CREATE TEMPORARY TABLE load_test_environment_guard (
    schema_name VARCHAR(64) NOT NULL CHECK (schema_name='library_management_staging')
);
INSERT INTO load_test_environment_guard(schema_name) VALUES (DATABASE());

INSERT IGNORE INTO categories(name, description)
VALUES ('Load Test', 'Synthetic catalogue records for local JMeter staging');
SET @load_test_category_id = (SELECT id FROM categories WHERE name='Load Test');
SET @load_test_password_hash = '$2a$10$SkewBWZgz3WteBLOZOu/GOIcifztzq9eN04n5nWkOgRyOZH3zhzZ.';

CREATE TEMPORARY TABLE load_test_digits (digit TINYINT NOT NULL PRIMARY KEY);
INSERT INTO load_test_digits(digit) VALUES (0),(1),(2),(3),(4),(5),(6),(7),(8),(9);
CREATE TEMPORARY TABLE load_test_numbers (n INT NOT NULL PRIMARY KEY);
INSERT INTO load_test_numbers(n)
WITH RECURSIVE number_sequence(n) AS (
    SELECT 1
    UNION ALL
    SELECT n + 1 FROM number_sequence WHERE n < 100
)
SELECT n FROM number_sequence;

INSERT IGNORE INTO users(name, email, password_hash, membership_id, role, status)
SELECT CONCAT('Load Test Student ', LPAD(n, 5, '0')),
       CONCAT('load-student-', LPAD(n, 5, '0'), '@library.local'), @load_test_password_hash,
       CONCAT('LOAD-STUDENT-', LPAD(n, 5, '0')), 'STUDENT', 'ACTIVE'
FROM load_test_numbers WHERE n <= 10;

INSERT IGNORE INTO users(name, email, password_hash, membership_id, role, status)
VALUES ('Load Test Librarian', 'load-librarian@library.local', @load_test_password_hash,
        'LOAD-LIBRARIAN', 'LIBRARIAN', 'ACTIVE');

CREATE TEMPORARY TABLE load_test_book_numbers (book_number INT NOT NULL PRIMARY KEY);
INSERT INTO load_test_book_numbers(book_number)
SELECT n FROM load_test_numbers WHERE n <= 10;
INSERT INTO load_test_book_numbers(book_number)
SELECT 1000 + n FROM load_test_numbers WHERE n <= 10;
INSERT INTO load_test_book_numbers(book_number)
SELECT 10 + n FROM load_test_numbers WHERE n <= 80;

INSERT IGNORE INTO books(title, author, isbn, category_id, description, publisher,
                         publication_year, total_copies, available_copies)
SELECT CONCAT('Load Test Book ', LPAD(book_number, 5, '0')),
       CONCAT('Load Test Author ', MOD(book_number, 10)),
       CONCAT('LT', LPAD(book_number, 11, '0')), @load_test_category_id,
       'Synthetic catalogue record for isolated local performance testing',
       'Campus Library Test Data', 2024, 2, 2
FROM load_test_book_numbers;

INSERT INTO book_issues(book_id, user_id, issue_date, due_date, status)
SELECT loan_book.id, student.id, CURRENT_DATE - INTERVAL 28 DAY,
       CURRENT_DATE - INTERVAL 14 DAY, 'OVERDUE'
FROM load_test_numbers n
JOIN users student
  ON student.email=CONCAT('load-student-', LPAD(n.n, 5, '0'), '@library.local')
JOIN books loan_book
  ON loan_book.isbn=CONCAT('LT', LPAD(n.n, 11, '0'))
WHERE n.n <= 10
  AND NOT EXISTS (
      SELECT 1 FROM book_issues existing
      WHERE existing.book_id=loan_book.id AND existing.user_id=student.id AND existing.return_date IS NULL
  );

UPDATE books reserved
SET reserved.available_copies = reserved.total_copies - (
    SELECT COUNT(*) FROM book_issues active_issue
    WHERE active_issue.book_id=reserved.id AND active_issue.return_date IS NULL
)
WHERE reserved.isbn BETWEEN 'LT00000000001' AND 'LT00000000010';

UPDATE books reserved
SET reserved.available_copies = reserved.total_copies - (
    SELECT COUNT(*) FROM book_issues active_issue
    WHERE active_issue.book_id=reserved.id AND active_issue.return_date IS NULL
)
WHERE reserved.isbn BETWEEN 'LT00000001001' AND 'LT00000001010';

DROP TEMPORARY TABLE load_test_book_numbers;
DROP TEMPORARY TABLE load_test_numbers;
DROP TEMPORARY TABLE load_test_digits;
DROP TEMPORARY TABLE load_test_environment_guard;
