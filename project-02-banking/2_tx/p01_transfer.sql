-- p01. Процедура transfer(p_from_number TEXT, p_to_number TEXT, p_amount NUMERIC)
--
-- Перевод суммы p_amount со счёта с номером p_from_number на счёт с номером p_to_number.
--
-- Ошибки — RAISE EXCEPTION … USING ERRCODE = '<код>':
--   BA001 — сумма <= 0 или перевод на тот же счёт;
--   BA002 — счёт не найден или закрыт;
--   BA003 — недостаточно средств.
--
-- Требования:
--   - обе строки account блокируются SELECT … FOR UPDATE в порядке возрастания id
--     (сначала счёт с меньшим id, потом с большим — независимо от того, откуда
--     и куда перевод);
--   - статус и остаток проверяются уже после блокировки;
--   - успешный перевод уменьшает остаток отправителя, увеличивает остаток
--     получателя и добавляет в operation строку kind = 'transfer', status = 'done'
--     (created_at не передавайте — его ставит DEFAULT);
--   - при любой ошибке ничего не меняется;
--   - без COMMIT и ROLLBACK внутри: транзакцией управляет вызывающий.
--
-- Пример вызова: CALL transfer('40817810000000000001', '40817810000000000002', 100.00)
--
-- Каркас (раскомментируйте и допишите):


   CREATE OR REPLACE PROCEDURE transfer(
    p_from_number TEXT,
    p_to_number TEXT,
    p_amount NUMERIC
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_from_id      INT;
    v_to_id        INT;
    v_from_status  TEXT;
    v_to_status    TEXT;
    v_from_balance NUMERIC(14, 2);
BEGIN
    IF p_amount IS NULL OR p_amount <= 0 THEN
        RAISE EXCEPTION 'Сумма перевода должна быть больше нуля: %', p_amount
            USING ERRCODE = 'BA001';
    END IF;

    IF p_from_number IS NULL OR p_to_number IS NULL OR p_from_number = p_to_number THEN
        RAISE EXCEPTION 'Некорректные счета или перевод на тот же счёт: % -> %', p_from_number, p_to_number
            USING ERRCODE = 'BA001';
    END IF;

    SELECT id INTO v_from_id
    FROM account
    WHERE number = p_from_number;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Счёт отправителя не найден: %', p_from_number
            USING ERRCODE = 'BA002';
    END IF;

    SELECT id INTO v_to_id
    FROM account
    WHERE number = p_to_number;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Счёт получателя не найден: %', p_to_number
            USING ERRCODE = 'BA002';
    END IF;

    PERFORM 1
    FROM account
    WHERE id IN (v_from_id, v_to_id)
    ORDER BY id
    FOR UPDATE;

    SELECT status, balance
    INTO v_from_status, v_from_balance
    FROM account
    WHERE id = v_from_id;

    SELECT status
    INTO v_to_status
    FROM account
    WHERE id = v_to_id;

    IF v_from_status <> 'active' THEN
        RAISE EXCEPTION 'Счёт отправителя закрыт: %', p_from_number
            USING ERRCODE = 'BA002';
    END IF;

    IF v_to_status <> 'active' THEN
        RAISE EXCEPTION 'Счёт получателя закрыт: %', p_to_number
            USING ERRCODE = 'BA002';
    END IF;

    IF v_from_balance < p_amount THEN
        RAISE EXCEPTION 'Недостаточно средств на счёте %: доступно %, требуется %',
            p_from_number, v_from_balance, p_amount
            USING ERRCODE = 'BA003';
    END IF;

    UPDATE account
    SET balance = balance - p_amount
    WHERE id = v_from_id;

    UPDATE account
    SET balance = balance + p_amount
    WHERE id = v_to_id;

    INSERT INTO operation (kind, from_account_id, to_account_id, amount, status)
    VALUES ('transfer', v_from_id, v_to_id, p_amount, 'done');
END;
$$;
-- Ваш SQL код здесь


