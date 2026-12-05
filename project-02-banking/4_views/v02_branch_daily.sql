-- v02. Дневная сводка по отделениям: branch_daily_summary
--
-- Создайте материализованное представление branch_daily_summary — дневную
-- сводку по отделениям. Берутся только проведённые (done) операции. Операция
-- относится к отделению клиента, которому принадлежит счёт-источник
-- (from_account_id), а если его нет (пополнение, начисление процентов) —
-- счёт-получатель; каждая операция считается ровно один раз. Столбцы, в таком
-- порядке:
--
-- branch_code — код отделения; day — день операции (DATE, по created_at);
-- operations_count — число операций за день; turnover — оборот: сумма amount
-- этих операций.
--
-- Представление должно быть материализованным (CREATE MATERIALIZED VIEW).
-- Колонки (строго в этом порядке): branch_code, day, operations_count,
-- turnover
-- Файл может содержать несколько операторов (например, DROP … IF EXISTS перед
-- CREATE); важно, чтобы после него представление существовало.
-- CURRENT_DATE, NOW() и CURRENT_TIMESTAMP запрещены.
--
-- Ваш SQL код здесь
DROP MATERIALIZED VIEW IF EXISTS branch_daily_summary;

CREATE MATERIALIZED VIEW branch_daily_summary AS
SELECT
    b.code AS branch_code,
    o.created_at::date AS day,
    COUNT(*) AS operations_count,
    SUM(o.amount)::NUMERIC(14, 2) AS turnover
FROM operation o
JOIN account a ON a.id = COALESCE(o.from_account_id, o.to_account_id)
JOIN client c ON c.id = a.client_id
JOIN branch b ON b.id = c.branch_id
WHERE o.status = 'done'
GROUP BY b.code, o.created_at::date;