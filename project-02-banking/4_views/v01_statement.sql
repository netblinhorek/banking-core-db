-- v01. Выписка по счетам: account_statement
--
-- Создайте обычное представление account_statement — выписку по счетам. В
-- выписку входят только проведённые (done) операции; по каждой операции строка
-- выписки есть у каждого затронутого счёта (у перевода — две: у отправителя и
-- у получателя). Столбцы, в таком порядке:
--
-- account_number — номер счёта; created_at — время операции; kind — тип
-- операции; signed_amount — сумма со знаком (входящая «+», исходящая «−»);
-- balance_after — остаток по счёту после этой операции (нарастающий итог по
-- signed_amount в порядке операций; порядок строго определён: по created_at, а
-- при равном времени — по id операции).
--
-- Представление должно быть обычным (CREATE VIEW).
-- Колонки (строго в этом порядке): account_number, created_at, kind,
-- signed_amount, balance_after
-- Файл может содержать несколько операторов (например, DROP … IF EXISTS перед
-- CREATE); важно, чтобы после него представление существовало.
-- CURRENT_DATE, NOW() и CURRENT_TIMESTAMP запрещены.
--
-- Ваш SQL код здесь
DROP VIEW IF EXISTS account_statement;

CREATE VIEW account_statement AS
WITH entries AS (
    SELECT
        id AS op_id,
        from_account_id AS account_id,
        created_at,
        kind,
        -amount AS signed_amount
    FROM operation
    WHERE status = 'done'
      AND from_account_id IS NOT NULL

    UNION ALL

    SELECT
        id AS op_id,
        to_account_id AS account_id,
        created_at,
        kind,
        amount AS signed_amount
    FROM operation
    WHERE status = 'done'
      AND to_account_id IS NOT NULL
)
SELECT
    a.number AS account_number,
    e.created_at,
    e.kind,
    e.signed_amount,
    SUM(e.signed_amount) OVER (
        PARTITION BY e.account_id
        ORDER BY e.created_at, e.op_id
    )::NUMERIC(14, 2) AS balance_after
FROM entries e
JOIN account a ON a.id = e.account_id;