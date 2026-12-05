-- q02. Отделения со средним переводом выше среднего по банку
--
-- Отделения, в которых средняя сумма перевода выше средней суммы перевода по
-- всему банку. Отделение перевода — отделение клиента-отправителя (владельца
-- счёта from_account_id). Учитываются только переводы (kind = 'transfer') со
-- статусом done за весь период данных. avg_transfer — средняя сумма перевода
-- отделения, округлённая до 2 знаков; turnover_share — доля отделения в общей
-- сумме таких переводов банка в процентах (0–100), округлённая до 2 знаков.
--
-- Колонки (строго в этом порядке): branch_code, avg_transfer, turnover_share
-- Сортировка: avg_transfer по убыванию, branch_code
--
-- Один оператор SELECT (или WITH … SELECT), без точки с запятой внутри.
-- Колонки — ровно с этими именами и в этом порядке, сортировка — как указано.
-- «Сегодня» — 2026-12-01. CURRENT_DATE, NOW() и CURRENT_TIMESTAMP запрещены:
-- даты пишите явно.
--
-- Ваш SQL код здесь

WITH transfer_ops AS (
    SELECT
        b.code AS branch_code,
        o.amount
    FROM operation o
    JOIN account a ON a.id = o.from_account_id
    JOIN client c ON c.id = a.client_id
    JOIN branch b ON b.id = c.branch_id
    WHERE o.kind = 'transfer'
      AND o.status = 'done'
),
branch_stats AS (
    SELECT
        branch_code,
        AVG(amount) AS raw_avg,
        SUM(amount) AS branch_sum
    FROM transfer_ops
    GROUP BY branch_code
),
bank_stats AS (
    SELECT
        AVG(amount) AS bank_avg,
        SUM(amount) AS bank_sum
    FROM transfer_ops
)
SELECT
    bs.branch_code,
    ROUND(bs.raw_avg, 2) AS avg_transfer,
    ROUND(bs.branch_sum * 100.0 / bk.bank_sum, 2) AS turnover_share
FROM branch_stats bs
CROSS JOIN bank_stats bk
WHERE bs.raw_avg > bk.bank_avg
ORDER BY avg_transfer DESC, bs.branch_code;