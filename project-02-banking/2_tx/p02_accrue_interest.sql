-- p02. Процедура accrue_interest(p_date DATE)
--
-- Начисление дневных процентов за дату p_date по всем активным вкладам
-- (kind = 'deposit', status = 'active').
--
-- Требования:
--   - сумма начисления: ROUND(balance * rate / 100 / 365, 2); если она 0 —
--     вклад пропускается;
--   - начисление увеличивает остаток вклада и добавляет в operation строку
--     kind = 'interest', status = 'done', to_account_id = вклад, interest_date = p_date;
--   - всё или ничего: при любой ошибке не меняется ни один счёт;
--   - повторный вызов на ту же дату ничего не начисляет и не падает с ошибкой;
--   - перед изменением вклады блокируются SELECT … ORDER BY id FOR UPDATE
--     (тот же порядок по id, что в transfer): процедура работает параллельно
--     с переводами без потери обновлений и без взаимных блокировок;
--   - без COMMIT и ROLLBACK внутри: транзакцией управляет вызывающий.
--
-- Пример вызова: CALL accrue_interest(DATE '2026-11-30')
--
-- Каркас (раскомментируйте и допишите):
--
CREATE OR REPLACE PROCEDURE accrue_interest(p_date DATE)
LANGUAGE plpgsql
AS $$
DECLARE
    v_rec      RECORD;
    v_interest NUMERIC(14, 2);
    v_inserted INT;
BEGIN
    IF p_date IS NULL THEN
        RAISE EXCEPTION 'Дата начисления процентов не может быть NULL';
    END IF;

    FOR v_rec IN
        SELECT id, balance, rate
        FROM account
        WHERE kind = 'deposit'
          AND status = 'active'
        ORDER BY id
        FOR UPDATE
    LOOP
        v_interest := ROUND(v_rec.balance * v_rec.rate / 100 / 365, 2);

        IF v_interest <= 0 THEN
            CONTINUE;
        END IF;

        v_inserted := NULL;

        INSERT INTO operation (kind, to_account_id, amount, status, interest_date)
        VALUES ('interest', v_rec.id, v_interest, 'done', p_date)
        ON CONFLICT (to_account_id, interest_date) WHERE kind = 'interest'
        DO NOTHING
        RETURNING 1 INTO v_inserted;

        IF v_inserted IS NOT NULL THEN
            UPDATE account
            SET balance = balance + v_interest
            WHERE id = v_rec.id;
        END IF;
    END LOOP;
END;
$$;
--
-- Ваш SQL код здесь
