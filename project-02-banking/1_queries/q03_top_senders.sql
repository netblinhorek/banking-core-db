-- q03. Топ-3 отправителя переводов в каждом отделении
--
-- Для каждого отделения — клиенты, занявшие первые три места по сумме
-- исходящих переводов за 2026 год (kind = 'transfer', status = 'done',
-- created_at в 2026 году; отделение — отделение клиента-отправителя).
-- total_sent — эта сумма, rank — место в отделении. Клиенты с одинаковой
-- суммой делят место, следующее место идёт сразу за ним (1, 2, 2, 3), поэтому
-- в отделении может быть больше трёх строк.
--
-- Колонки (строго в этом порядке): branch_code, client_id, total_sent, rank
-- Сортировка: branch_code, rank, client_id
--
-- Один оператор SELECT (или WITH … SELECT), без точки с запятой внутри.
-- Колонки — ровно с этими именами и в этом порядке, сортировка — как указано.
-- «Сегодня» — 2026-12-01. CURRENT_DATE, NOW() и CURRENT_TIMESTAMP запрещены:
-- даты пишите явно.
--
-- Ваш SQL код здесь

WITH client_transfers AS (
    SELECT
        b.code AS branch_code,
        c.id AS client_id,
        SUM(o.amount) AS total_sent
    FROM operation o
    JOIN account a ON a.id = o.from_account_id
    JOIN client c ON c.id = a.client_id
    JOIN branch b ON b.id = c.branch_id
    WHERE o.kind = 'transfer'
      AND o.status = 'done'
      AND o.created_at >= '2026-01-01'
      AND o.created_at < '2027-01-01'
    GROUP BY b.code, c.id
),
ranked_senders AS (
    SELECT
        branch_code,
        client_id,
        total_sent,
        DENSE_RANK() OVER (
            PARTITION BY branch_code
            ORDER BY total_sent DESC
        ) AS rank
    FROM client_transfers
)
SELECT
    branch_code,
    client_id,
    total_sent,
    rank
FROM ranked_senders
WHERE rank <= 3
ORDER BY branch_code, rank, client_id;