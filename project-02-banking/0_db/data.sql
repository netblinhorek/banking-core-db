-- Проект 2 «Т-Банк: переводы». Данные выдаются готовыми: НЕ МЕНЯЙТЕ этот файл.
--
-- Генерация детерминирована (setseed): у всех одинаковые данные при каждой загрузке.
-- Операции — за период 2026-01-01 … 2026-11-30; «сегодня» для всех заданий — 2026-12-01.
-- Остаток счёта в конце считается из операций: balance = входящие done − исходящие done.
-- Временные таблицы t_* живут только во время загрузки и удаляются в конце.

SELECT setseed(0.42);
SET max_parallel_workers_per_gather = 0;  -- параллельный план сломал бы повторяемость random()

-- ---------------------------------------------------------------- отделения
INSERT INTO branch (id, code, name, city) VALUES
    (1,  'MSK-01', 'Отделение «Тверская»',       'Москва'),
    (2,  'MSK-02', 'Отделение «Арбат»',          'Москва'),
    (3,  'MSK-03', 'Отделение «Таганка»',        'Москва'),
    (4,  'MSK-04', 'Отделение «Сокол»',          'Москва'),
    (5,  'MSK-05', 'Отделение «Перово»',         'Москва'),
    (6,  'SPB-01', 'Отделение «Невский»',        'Санкт-Петербург'),
    (7,  'SPB-02', 'Отделение «Петроградское»',  'Санкт-Петербург'),
    (8,  'SPB-03', 'Отделение «Купчино»',        'Санкт-Петербург'),
    (9,  'KZN-01', 'Отделение «Центральное»',    'Казань'),
    (10, 'KZN-02', 'Отделение «Савиново»',       'Казань'),
    (11, 'EKB-01', 'Отделение «Центральное»',    'Екатеринбург'),
    (12, 'EKB-02', 'Отделение «Уралмаш»',        'Екатеринбург'),
    (13, 'NSK-01', 'Отделение «Центральное»',    'Новосибирск'),
    (14, 'NSK-02', 'Отделение «Академгородок»',  'Новосибирск'),
    (15, 'NNV-01', 'Отделение «Центральное»',    'Нижний Новгород'),
    (16, 'SAM-01', 'Отделение «Центральное»',    'Самара'),
    (17, 'ROV-01', 'Отделение «Центральное»',    'Ростов-на-Дону'),
    (18, 'KRD-01', 'Отделение «Центральное»',    'Краснодар'),
    (19, 'KRD-02', 'Отделение «Фестивальный»',   'Краснодар'),
    (20, 'UFA-01', 'Отделение «Центральное»',    'Уфа'),
    (21, 'PRM-01', 'Отделение «Центральное»',    'Пермь'),
    (22, 'VRN-01', 'Отделение «Центральное»',    'Воронеж'),
    (23, 'VLG-01', 'Отделение «Центральное»',    'Волгоград'),
    (24, 'OMS-01', 'Отделение «Центральное»',    'Омск'),
    (25, 'CHL-01', 'Отделение «Центральное»',    'Челябинск'),
    (26, 'KRS-01', 'Отделение «Центральное»',    'Красноярск'),
    (27, 'TMN-01', 'Отделение «Центральное»',    'Тюмень'),
    (28, 'IRK-01', 'Отделение «Центральное»',    'Иркутск'),
    (29, 'VLD-01', 'Отделение «Центральное»',    'Владивосток'),
    (30, 'KGD-01', 'Отделение «Центральное»',    'Калининград');

-- ---------------------------------------------------------------- клиенты (20 000)
INSERT INTO client (id, email, full_name, birth_date, branch_id, registered_at)
WITH r AS MATERIALIZED (
    SELECT g, random() AS r_sex, random() AS r_last, random() AS r_first, random() AS r_mid,
           random() AS r_birth, random() AS r_branch, random() AS r_reg
    FROM generate_series(1, 20000) AS g
), n AS (
    SELECT ARRAY['Иванов','Петров','Смирнов','Кузнецов','Попов','Васильев','Соколов','Михайлов',
                 'Новиков','Фёдоров','Морозов','Волков','Алексеев','Лебедев','Семёнов','Егоров',
                 'Павлов','Козлов','Степанов','Николаев','Орлов','Андреев','Макаров','Никитин',
                 'Захаров','Зайцев','Соловьёв','Борисов','Яковлев','Григорьев','Романов','Воробьёв',
                 'Сергеев','Кузьмин','Фролов','Александров','Дмитриев','Королёв','Гусев','Киселёв'] AS last,
           ARRAY['Александр','Дмитрий','Максим','Сергей','Андрей','Алексей','Артём','Илья','Кирилл',
                 'Михаил','Никита','Матвей','Роман','Егор','Иван','Павел','Владимир','Денис',
                 'Евгений','Олег'] AS first_m,
           ARRAY['Анастасия','Мария','Анна','Виктория','Екатерина','Наталья','Марина','Полина',
                 'Дарья','Алина','Ирина','Елена','Ольга','Татьяна','Юлия','Ксения','Светлана',
                 'Вероника','Алёна','Софья'] AS first_f,
           ARRAY['Александрович','Дмитриевич','Сергеевич','Андреевич','Алексеевич','Михайлович',
                 'Иванович','Павлович','Владимирович','Евгеньевич','Олегович','Николаевич',
                 'Викторович','Игоревич','Юрьевич'] AS mid_m,
           ARRAY['Александровна','Дмитриевна','Сергеевна','Андреевна','Алексеевна','Михайловна',
                 'Ивановна','Павловна','Владимировна','Евгеньевна','Олеговна','Николаевна',
                 'Викторовна','Игоревна','Юрьевна'] AS mid_f
)
SELECT r.g,
       format('client%s@example.ru', lpad(r.g::text, 5, '0')),
       CASE WHEN r.r_sex < 0.5
            THEN n.last[1 + floor(r.r_last * 40)::int] || ' ' || n.first_m[1 + floor(r.r_first * 20)::int]
                 || ' ' || n.mid_m[1 + floor(r.r_mid * 15)::int]
            ELSE n.last[1 + floor(r.r_last * 40)::int] || 'а ' || n.first_f[1 + floor(r.r_first * 20)::int]
                 || ' ' || n.mid_f[1 + floor(r.r_mid * 15)::int]
       END,
       DATE '1950-01-01' + floor(r.r_birth * (DATE '2006-01-01' - DATE '1950-01-01'))::int,
       1 + floor(r.r_branch * 30)::int,
       date_trunc('second', TIMESTAMP '2015-01-01' + r.r_reg * (TIMESTAMP '2026-05-31' - TIMESTAMP '2015-01-01'))
FROM r CROSS JOIN n
ORDER BY r.g;

-- ---------------------------------------------------------------- счета (~40 000, ~25 % вкладов)
-- У клиента 1–3 счёта. t_start — время первого пополнения (deposit_in), t_end — время закрытия
-- (у активных — конец периода); все остальные операции счёта лежат между ними.
CREATE TEMP TABLE t_cli AS
SELECT id AS client_id, registered_at::date AS reg,
       1 + (random() < 0.65)::int + (random() < 0.35)::int AS n
FROM client;

CREATE TEMP TABLE t_acc0 AS
SELECT row_number() OVER (ORDER BY c.client_id, k)::int AS id, c.client_id, k, c.reg
FROM t_cli AS c CROSS JOIN LATERAL generate_series(1, c.n) AS k
ORDER BY 1;

CREATE TEMP TABLE t_acc1 AS
SELECT id, client_id, k, reg, random() AS r_kind, random() AS r_status, random() AS r_open,
       random() AS r_rate, random() AS r_start, random() AS r_end, random() AS r_cush
FROM t_acc0;

CREATE TEMP TABLE t_acc AS
SELECT id, client_id, kind, status, rate, opened_at, r_cush,
       date_trunc('second', greatest(opened_at, DATE '2026-01-01') + INTERVAL '8 hours'
                            + r_start * INTERVAL '10 days') AS t_start,
       r_end
FROM (
    SELECT id, client_id, r_start, r_end, r_cush,
           CASE WHEN id <= 2 THEN 'current'
                WHEN k = 1 AND r_kind < 0.06 THEN 'deposit'
                WHEN k > 1 AND r_kind < 0.44 THEN 'deposit'
                ELSE 'current' END AS kind,
           CASE WHEN id > 2 AND r_status < 0.03 THEN 'closed' ELSE 'active' END AS status,
           reg + floor(r_open * (DATE '2026-06-30' - reg))::int AS opened_at,
           r_rate
    FROM t_acc1
) AS a
CROSS JOIN LATERAL (SELECT CASE WHEN a.kind = 'deposit' THEN 5 + floor(a.r_rate * 27) * 0.5 END AS rate) AS rr
ORDER BY id;

ALTER TABLE t_acc ADD COLUMN t_end TIMESTAMP;
UPDATE t_acc SET t_end = CASE
    WHEN status = 'closed'
        THEN date_trunc('second', t_start + INTERVAL '20 days'
                                  + r_end * (TIMESTAMP '2026-11-20' - t_start - INTERVAL '20 days'))
    ELSE TIMESTAMP '2026-11-30 23:59:00' END;

INSERT INTO account (id, number, client_id, kind, balance, rate, status, opened_at)
SELECT id,
       CASE kind WHEN 'current' THEN '40817810' ELSE '42305810' END || lpad(id::text, 12, '0'),
       client_id, kind, 0, rate, status, opened_at
FROM t_acc
ORDER BY id;

-- ---------------------------------------------------------------- дополнительные клиенты и счета
INSERT INTO client (id, email, full_name, birth_date, branch_id, registered_at) VALUES
    (20001, 'client20001@example.ru', 'Орлова Ксения Павловна',        DATE '1991-04-17', 1, TIMESTAMP '2025-03-14 11:02:45'),
    (20002, 'client20002@example.ru', 'Гусев Матвей Игоревич',         DATE '1998-11-02', 1, TIMESTAMP '2026-02-27 16:40:10'),
    (20003, 'client20003@example.ru', 'Лебедева Полина Андреевна',     DATE '1987-07-23', 2, TIMESTAMP '2024-09-10 09:15:00'),
    (20004, 'client20004@example.ru', 'Фролов Денис Олегович',         DATE '1979-01-30', 2, TIMESTAMP '2023-05-05 14:20:31'),
    (20005, 'client20005@example.ru', 'Захарова Елена Викторовна',     DATE '1965-09-12', 3, TIMESTAMP '2024-02-01 10:00:00'),
    (20006, 'client20006@example.ru', 'Борисов Кирилл Сергеевич',      DATE '1983-03-08', 3, TIMESTAMP '2022-01-10 12:30:00'),
    (20007, 'client20007@example.ru', 'Яковлева Дарья Николаевна',     DATE '1972-12-19', 3, TIMESTAMP '2024-01-15 15:45:00'),
    (20008, 'client20008@example.ru', 'Сергеев Никита Юрьевич',        DATE '2001-06-05', 2, TIMESTAMP '2025-01-01 13:13:13'),
    (20009, 'client20009@example.ru', 'Королёва Анна Михайловна',      DATE '1958-02-28', 4, TIMESTAMP '2025-01-01 10:10:10'),
    (20010, 'client20010@example.ru', 'Дмитриев Павел Алексеевич',     DATE '1969-10-10', 4, TIMESTAMP '2025-01-01 10:20:30'),
    (20011, 'client20011@example.ru', 'Киселёв Роман Евгеньевич',      DATE '1990-08-21', 2, TIMESTAMP '2024-01-01 09:00:00');

CREATE TEMP TABLE t_extra_acc (
    ord INT GENERATED ALWAYS AS IDENTITY, tag TEXT PRIMARY KEY, client_id INT, kind TEXT, status TEXT,
    rate NUMERIC(5, 2), opened_at DATE, id INT
);
INSERT INTO t_extra_acc (tag, client_id, kind, status, rate, opened_at) VALUES
    ('a01', 20001, 'current', 'active', NULL,  DATE '2025-03-14'),
    ('a02', 20002, 'current', 'active', NULL,  DATE '2026-03-01'),
    ('a03', 20002, 'deposit', 'active', 8.00,  DATE '2026-03-02'),
    ('a04', 20003, 'current', 'active', NULL,  DATE '2024-09-10'),
    ('a05', 20004, 'current', 'closed', NULL,  DATE '2023-05-05'),
    ('a06', 20005, 'deposit', 'active', 9.50,  DATE '2024-02-01'),
    ('a07', 20005, 'deposit', 'active', 11.00, DATE '2025-06-01'),
    ('a08', 20006, 'current', 'closed', NULL,  DATE '2022-01-10'),
    ('a09', 20006, 'current', 'closed', NULL,  DATE '2023-04-04'),
    ('a10', 20007, 'deposit', 'closed', 10.00, DATE '2024-01-15'),
    ('a11', 20008, 'current', 'active', NULL,  DATE '2025-01-01'),
    ('a12', 20009, 'deposit', 'active', 12.00, DATE '2025-01-01'),
    ('a13', 20009, 'deposit', 'active', 7.50,  DATE '2025-01-01'),
    ('a14', 20010, 'deposit', 'active', 15.00, DATE '2025-01-01'),
    ('a15', 20010, 'deposit', 'active', 5.00,  DATE '2025-01-01'),
    ('a16', 20011, 'current', 'active', NULL,  DATE '2024-01-01'),
    ('a17', 20011, 'current', 'active', NULL,  DATE '2024-01-01'),
    ('a18', 20011, 'current', 'active', NULL,  DATE '2024-01-01'),
    ('a19', 20011, 'current', 'active', NULL,  DATE '2024-01-01'),
    ('a20', 20011, 'current', 'active', NULL,  DATE '2024-01-01'),
    ('a21', 20011, 'current', 'active', NULL,  DATE '2024-01-01'),
    ('a22', 20011, 'current', 'active', NULL,  DATE '2024-01-01'),
    ('a23', 20011, 'current', 'active', NULL,  DATE '2024-01-01'),
    ('a24', 20011, 'current', 'active', NULL,  DATE '2024-01-01'),
    ('a25', 20011, 'current', 'active', NULL,  DATE '2024-01-01');
UPDATE t_extra_acc SET id = (SELECT max(id) FROM account) + ord;

INSERT INTO account (id, number, client_id, kind, balance, rate, status, opened_at)
SELECT id, CASE kind WHEN 'current' THEN '40817810' ELSE '42305810' END || lpad(id::text, 12, '0'),
       client_id, kind, 0, rate, status, opened_at
FROM t_extra_acc
ORDER BY id;

-- ---------------------------------------------------------------- операции
CREATE TEMP TABLE t_ops (
    src INT, seq INT, kind TEXT, from_id INT, to_id INT, amount NUMERIC(14, 2), status TEXT,
    created_at TIMESTAMP, interest_date DATE
);

-- кто отправляет: любой обычный счёт; кто получает: активный счёт, открытый до 2026 года
CREATE TEMP TABLE t_snd AS
SELECT row_number() OVER (ORDER BY id)::int AS rn, id, t_start, t_end FROM t_acc ORDER BY id;
CREATE TEMP TABLE t_rcv AS
SELECT row_number() OVER (ORDER BY id)::int AS rn, id FROM t_acc
WHERE status = 'active' AND opened_at < DATE '2026-01-01' ORDER BY id;

-- переводы
CREATE TEMP TABLE t_tr AS
SELECT g, random() AS r_s, random() AS r_r, random() AS r_t, random() AS r_a, random() AS r_st
FROM generate_series(1, 425000) AS g;

INSERT INTO t_ops
SELECT 1, t.g, 'transfer', s.id, r.id,
       round((50 + t.r_a ^ 3 * 60000)::numeric * CASE WHEN t.r_st >= 0.005 AND t.r_st < 0.02 THEN 4 ELSE 1 END, 2),
       CASE WHEN t.r_st < 0.005 THEN 'pending' WHEN t.r_st < 0.02 THEN 'rejected' ELSE 'done' END,
       date_trunc('second', s.t_start + INTERVAL '1 minute' + t.r_t * (s.t_end - s.t_start - INTERVAL '1 minute')),
       NULL
FROM t_tr AS t
JOIN t_snd AS s ON s.rn = 1 + floor(t.r_s * (SELECT count(*) FROM t_snd))::int
JOIN t_rcv AS r ON r.rn = 1 + floor(t.r_r * (SELECT count(*) FROM t_rcv))::int
WHERE s.id <> r.id;

-- снятия наличных
CREATE TEMP TABLE t_wd AS
SELECT g, random() AS r_s, random() AS r_t, random() AS r_a FROM generate_series(1, 14000) AS g;

INSERT INTO t_ops
SELECT 2, w.g, 'withdraw', s.id, NULL, round((100 + w.r_a ^ 2 * 20000)::numeric, 2), 'done',
       date_trunc('second', s.t_start + INTERVAL '1 minute' + w.r_t * (s.t_end - s.t_start - INTERVAL '1 minute')),
       NULL
FROM t_wd AS w
JOIN t_snd AS s ON s.rn = 1 + floor(w.r_s * (SELECT count(*) FROM t_snd))::int;

-- проценты по вкладам раз в квартал (interest_date — 1 апреля, 1 июля, 1 октября)
CREATE TEMP TABLE t_int0 AS
SELECT row_number() OVER (ORDER BY a.id, d.idate)::int AS seq, a.id, d.idate
FROM t_acc AS a
CROSS JOIN (VALUES (DATE '2026-04-01'), (DATE '2026-07-01'), (DATE '2026-10-01')) AS d (idate)
WHERE a.kind = 'deposit' AND a.t_start < d.idate AND a.t_end > d.idate + 1
ORDER BY 1;

CREATE TEMP TABLE t_int AS
SELECT seq, id, idate, random() AS r_t, random() AS r_a FROM t_int0;

INSERT INTO t_ops
SELECT 3, seq, 'interest', NULL, id, round((10 + r_a * 3000)::numeric, 2), 'done',
       date_trunc('second', idate + INTERVAL '2 hours' + r_t * INTERVAL '1 hour'), idate
FROM t_int;

-- дополнительные операции
CREATE TEMP TABLE t_extra_op (
    ord INT GENERATED ALWAYS AS IDENTITY, kind TEXT, from_tag TEXT, to_tag TEXT, amount NUMERIC(14, 2),
    status TEXT, created_at TIMESTAMP
);
INSERT INTO t_extra_op (kind, from_tag, to_tag, amount, status, created_at) VALUES
    ('deposit_in', NULL,  'a16',  2000000.00, 'done', TIMESTAMP '2026-01-05 09:01:00'),
    ('deposit_in', NULL,  'a17',  2000000.00, 'done', TIMESTAMP '2026-01-05 09:02:00'),
    ('deposit_in', NULL,  'a18',  2000000.00, 'done', TIMESTAMP '2026-01-05 09:03:00'),
    ('deposit_in', NULL,  'a19',  2000000.00, 'done', TIMESTAMP '2026-01-05 09:04:00'),
    ('deposit_in', NULL,  'a20',  2000000.00, 'done', TIMESTAMP '2026-01-05 09:05:00'),
    ('deposit_in', NULL,  'a21',  2000000.00, 'done', TIMESTAMP '2026-01-05 09:06:00'),
    ('deposit_in', NULL,  'a22',  2000000.00, 'done', TIMESTAMP '2026-01-05 09:07:00'),
    ('deposit_in', NULL,  'a23',  2000000.00, 'done', TIMESTAMP '2026-01-05 09:08:00'),
    ('deposit_in', NULL,  'a24',  2000000.00, 'done', TIMESTAMP '2026-01-05 09:09:00'),
    ('deposit_in', NULL,  'a25',  2000000.00, 'done', TIMESTAMP '2026-01-05 09:10:00'),
    ('deposit_in', NULL,  'a01',    60000.00, 'done', TIMESTAMP '2026-01-12 10:20:00'),
    ('transfer',   'a01', 'a18',     1200.00, 'done', TIMESTAMP '2026-10-05 10:15:00'),
    ('transfer',   'a01', 'a18',     2500.00, 'done', TIMESTAMP '2026-10-17 18:40:12'),
    ('withdraw',   'a01', NULL,       800.00, 'done', TIMESTAMP '2026-10-29 13:05:45'),
    ('transfer',   'a19', 'a01',     3000.00, 'done', TIMESTAMP '2026-11-10 09:30:00'),
    ('deposit_in', NULL,  'a03',    20000.00, 'done', TIMESTAMP '2026-03-02 11:00:00'),
    ('deposit_in', NULL,  'a04',   100000.00, 'done', TIMESTAMP '2026-02-03 09:00:00'),
    ('withdraw',   'a04', NULL,      2000.00, 'done', TIMESTAMP '2026-06-01 15:22:10'),
    ('transfer',   'a04', 'a20',    15000.00, 'done', TIMESTAMP '2026-11-15 12:00:00'),
    ('transfer',   'a21', 'a04',     4000.00, 'done', TIMESTAMP '2026-11-15 12:00:00'),
    ('deposit_in', NULL,  'a05',     5000.00, 'done', TIMESTAMP '2026-01-20 10:00:00'),
    ('deposit_in', NULL,  'a06',   150000.00, 'done', TIMESTAMP '2026-01-15 12:00:00'),
    ('deposit_in', NULL,  'a07',   300000.00, 'done', TIMESTAMP '2026-02-10 12:00:00'),
    ('deposit_in', NULL,  'a08',    10000.00, 'done', TIMESTAMP '2026-01-10 10:00:00'),
    ('withdraw',   'a08', NULL,     10000.00, 'done', TIMESTAMP '2026-03-01 10:00:00'),
    ('deposit_in', NULL,  'a09',     5000.00, 'done', TIMESTAMP '2026-02-01 10:00:00'),
    ('transfer',   'a09', 'a22',     5000.00, 'done', TIMESTAMP '2026-04-15 16:45:00'),
    ('deposit_in', NULL,  'a10',    50000.00, 'done', TIMESTAMP '2026-01-25 10:00:00'),
    ('deposit_in', NULL,  'a11',      100.00, 'done', TIMESTAMP '2026-01-05 10:00:00'),
    ('deposit_in', NULL,  'a12',   100000.00, 'done', TIMESTAMP '2026-01-09 12:00:00'),
    ('deposit_in', NULL,  'a13',   250000.00, 'done', TIMESTAMP '2026-01-09 12:05:00'),
    ('deposit_in', NULL,  'a14',  1000000.00, 'done', TIMESTAMP '2026-01-09 12:10:00'),
    ('deposit_in', NULL,  'a15',       10.00, 'done', TIMESTAMP '2026-01-09 12:15:00');

INSERT INTO t_ops
SELECT 9, o.ord, o.kind, f.id, t.id, o.amount, o.status, o.created_at, NULL
FROM t_extra_op AS o
LEFT JOIN t_extra_acc AS f ON f.tag = o.from_tag
LEFT JOIN t_extra_acc AS t ON t.tag = o.to_tag;

-- дополнительные операции
WITH tot AS (
    SELECT a.client_id, sum(o.amount) AS s
    FROM t_ops AS o JOIN account AS a ON a.id = o.from_id JOIN client AS c ON c.id = a.client_id
    WHERE o.kind = 'transfer' AND o.status = 'done' AND c.branch_id = 9
    GROUP BY a.client_id
), rk AS (
    SELECT client_id, s, row_number() OVER (ORDER BY s DESC, client_id) AS rn FROM tot
), src AS (
    SELECT (SELECT min(a.id) FROM account AS a WHERE a.client_id = r3.client_id AND a.status = 'active') AS acc,
           r2.s - r3.s AS diff
    FROM rk AS r2 JOIN rk AS r3 ON r2.rn = 2 AND r3.rn = 3
)
INSERT INTO t_ops
SELECT 4, x.seq, 'transfer', src.acc, (SELECT id FROM t_extra_acc WHERE tag = 'a25'), x.amount, x.status, x.ts, NULL
FROM src
CROSS JOIN LATERAL (VALUES (1, src.diff, 'done', TIMESTAMP '2026-11-20 14:30:00'),
                           (2, 777.00,   'rejected', TIMESTAMP '2026-08-12 11:11:11')) AS x (seq, amount, status, ts);

-- первое пополнение обычного счёта покрывает все его будущие расходы плюс запас:
-- остаток по времени никогда не уходит в минус
INSERT INTO t_ops
SELECT 0, a.id, 'deposit_in', NULL, a.id,
       coalesce(o.s, 0) + round((300 + a.r_cush ^ 2 * 300000)::numeric, 2), 'done', a.t_start, NULL
FROM t_acc AS a
LEFT JOIN (SELECT from_id, sum(amount) AS s FROM t_ops WHERE status = 'done' GROUP BY from_id) AS o
       ON o.from_id = a.id;

-- закрытые обычные счета: остаток снимается в момент закрытия
INSERT INTO t_ops
SELECT 5, a.id, 'withdraw', a.id, NULL, b.bal, 'done', a.t_end + INTERVAL '1 second', NULL
FROM t_acc AS a
JOIN (SELECT acc, sum(d) AS bal FROM (
          SELECT to_id AS acc, amount AS d FROM t_ops WHERE status = 'done' AND to_id IS NOT NULL
          UNION ALL
          SELECT from_id, -amount FROM t_ops WHERE status = 'done' AND from_id IS NOT NULL) AS m
      GROUP BY acc) AS b ON b.acc = a.id
WHERE a.status = 'closed' AND b.bal > 0;

INSERT INTO operation (kind, from_account_id, to_account_id, amount, status, created_at, interest_date)
SELECT kind, from_id, to_id, amount, status, created_at, interest_date
FROM t_ops
ORDER BY created_at, src, seq;

-- ---------------------------------------------------------------- остатки из операций
UPDATE account AS a SET balance = b.bal
FROM (SELECT acc, sum(d) AS bal FROM (
          SELECT to_account_id AS acc, amount AS d FROM operation WHERE status = 'done' AND to_account_id IS NOT NULL
          UNION ALL
          SELECT from_account_id, -amount FROM operation WHERE status = 'done' AND from_account_id IS NOT NULL) AS m
      GROUP BY acc) AS b
WHERE b.acc = a.id;

SELECT setval(pg_get_serial_sequence('branch', 'id'), (SELECT max(id) FROM branch));
SELECT setval(pg_get_serial_sequence('client', 'id'), (SELECT max(id) FROM client));
SELECT setval(pg_get_serial_sequence('account', 'id'), (SELECT max(id) FROM account));

DROP TABLE t_cli, t_acc0, t_acc1, t_acc, t_snd, t_rcv, t_tr, t_wd, t_int0, t_int, t_extra_acc, t_extra_op, t_ops;
RESET max_parallel_workers_per_gather;
