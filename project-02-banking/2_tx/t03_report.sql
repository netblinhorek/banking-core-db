-- t03. Согласованный отчёт об остатках
--
-- Согласованный отчёт об остатках: одна транзакция, в ней два отдельных SELECT.
--
--   1) остатки по отделениям — по строке на каждое отделение, колонки
--      branch_code, total_balance (сумма balance счетов клиентов отделения);
--   2) общий остаток банка — одна строка, колонка bank_total (сумма balance всех
--      счетов).
--
-- Сумма total_balance по всем отделениям должна совпадать с bank_total, даже когда
-- параллельно идут переводы, пополнения, снятия и начисление процентов. Отчёт
-- одним оператором (через ROLLUP или окно) не принимается: нужны именно два
-- SELECT. Уровень изоляции выберите сами.
--
-- Файл — обычный SQL-скрипт без метакоманд psql (\set, \echo и других
-- команд с «\»). Он выполняется оператор за оператором, транзакцию открывайте
-- и завершайте сами (BEGIN … в начале, COMMIT в конце).
-- Объяснение — в 2_tx/t03_answer.md.
--
-- Ваш SQL код здесь

BEGIN TRANSACTION ISOLATION LEVEL REPEATABLE READ READ ONLY;

SELECT
    b.code AS branch_code,
    COALESCE(SUM(a.balance), 0)::NUMERIC(14, 2) AS total_balance
FROM branch b
LEFT JOIN client c ON c.branch_id = b.id
LEFT JOIN account a ON a.client_id = c.id
GROUP BY b.id, b.code
ORDER BY b.code;

SELECT
    COALESCE(SUM(balance), 0)::NUMERIC(14, 2) AS bank_total
FROM account;

COMMIT;