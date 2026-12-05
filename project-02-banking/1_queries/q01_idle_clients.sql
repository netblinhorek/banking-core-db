-- q01. Клиенты без исходящих операций за ноябрь
--
-- Клиенты отделения с кодом MSK-01, у которых за ноябрь 2026 года (с
-- 2026-11-01 включительно до 2026-12-01 не включительно) нет ни одной
-- исходящей операции. Исходящая операция — любая операция (любого вида и
-- статуса), у которой from_account_id — один из счетов клиента. Для каждого
-- клиента выведите число всех его счетов (любого вида и статуса).
--
-- Колонки (строго в этом порядке): client_id, full_name, accounts_count
-- Сортировка: client_id
--
-- Один оператор SELECT (или WITH … SELECT), без точки с запятой внутри.
-- Колонки — ровно с этими именами и в этом порядке, сортировка — как указано.
-- «Сегодня» — 2026-12-01. CURRENT_DATE, NOW() и CURRENT_TIMESTAMP запрещены:
-- даты пишите явно.
--
-- Ваш SQL код здесь

SELECT
    c.id AS client_id,
    c.full_name,
    COUNT(a.id) AS accounts_count
FROM client c
JOIN branch b ON c.branch_id = b.id
LEFT JOIN account a ON a.client_id = c.id
WHERE b.code = 'MSK-01'
  AND NOT EXISTS (
      SELECT 1
      FROM account a_out
      JOIN operation o ON o.from_account_id = a_out.id
      WHERE a_out.client_id = c.id
        AND o.created_at >= '2026-11-01'
        AND o.created_at < '2026-12-01'
  )
GROUP BY c.id, c.full_name
ORDER BY c.id;