-- Медленные запросы блока 3. НЕ МЕНЯЙТЕ этот файл: чекер берёт запросы отсюда.
-- Параметры (счёт, даты) подставлены конкретными значениями.

-- i01
-- История исходящих операций счёта 26573 за апрель–сентябрь 2026 года, по времени.
SELECT id, kind, to_account_id, amount, status, created_at
FROM operation
WHERE from_account_id = 26573
  AND created_at BETWEEN TIMESTAMP '2026-04-01 00:00:00' AND TIMESTAMP '2026-09-30 23:59:59'
ORDER BY created_at;

-- i02
-- Сумма исходящих операций счёта 26573 за ноябрь 2026 года.
SELECT SUM(amount) AS total_out
FROM operation
WHERE from_account_id = 26573
  AND created_at >= TIMESTAMP '2026-11-01 00:00:00'
  AND created_at <  TIMESTAMP '2026-12-01 00:00:00';

-- i03
-- Очередь операций в статусе pending: от самых старых к новым.
SELECT id, kind, from_account_id, to_account_id, amount, created_at
FROM operation
WHERE status = 'pending'
ORDER BY created_at;

-- i04
-- Все переводы за ноябрь 2026 года: число и сумма по дням.
SELECT created_at::date AS day, COUNT(*) AS transfers, SUM(amount) AS total
FROM operation
WHERE kind = 'transfer'
  AND created_at >= TIMESTAMP '2026-11-01 00:00:00'
  AND created_at <  TIMESTAMP '2026-12-01 00:00:00'
GROUP BY created_at::date
ORDER BY day;
