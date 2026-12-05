# Блок 3: индексы и EXPLAIN

Ответьте своими словами на каждый вопрос.

Планы вставляйте блоками кода (```), можно сокращать до значимых строк.

**1. Для каждого из запросов i01, i02, i03: план до и после создания индекса (кусок вывода EXPLAIN ANALYZE), какой индекс вы создали и почему колонки в нём именно в таком порядке.**

### Запрос `i01` (история исходящих операций счёта за период, с сортировкой по времени)

* Созданный индекс:

      CREATE INDEX idx_operation_from_account_created_at
          ON operation (from_account_id, created_at)
          INCLUDE (amount);

* Почему такой порядок колонок: сначала идёт `from_account_id`, потому что в `WHERE` по нему стоит условие строгого равенства (`from_account_id = 26573`), а затем `created_at`, по которому идёт поиск диапазона (`BETWEEN ...`) и сортировка (`ORDER BY created_at`). Если поставить `created_at` первым, индекс не сможет отсечь нужный счёт сразу, а при порядке `(from_account_id, created_at)` записи конкретного счёта уже лежат отсортированными по времени.

* План ДО создания индекса (`164.410 ms`, полный проход по таблице и сортировка в памяти):

      Gather Merge  (cost=9674.37..9674.95 rows=5 width=41) (actual time=160.097..164.323 rows=18.00 loops=1)
        ->  Sort  (cost=8674.34..8674.35 rows=2 width=41) (actual time=11.713..11.715 rows=6.00 loops=3)
              Sort Key: created_at
              ->  Parallel Seq Scan on operation  (cost=0.00..8674.33 rows=2 width=41) (actual time=3.279..11.660 rows=6.00 loops=3)
                    Filter: ((created_at >= '2026-04-01 00:00:00'::timestamp without time zone) AND (created_at <= '2026-09-30 23:59:59'::timestamp without time zone) AND (from_account_id = 26573))
                    Rows Removed by Filter: 169381
      Execution Time: 164.410 ms

* План ПОСЛЕ создания индекса (`0.260 ms`, точечный поиск по индексу):

      Sort  (cost=28.06..28.07 rows=6 width=41) (actual time=0.200..0.201 rows=18.00 loops=1)
        Sort Key: created_at
        ->  Bitmap Heap Scan on operation  (cost=4.50..27.98 rows=6 width=41) (actual time=0.100..0.171 rows=18.00 loops=1)
              Recheck Cond: ((from_account_id = 26573) AND (created_at >= '2026-04-01 00:00:00'::timestamp without time zone) AND (created_at <= '2026-09-30 23:59:59'::timestamp without time zone))
              ->  Bitmap Index Scan on idx_operation_from_account_created_at  (cost=0.00..4.50 rows=6 width=0) (actual time=0.074..0.074 rows=18.00 loops=1)
      Execution Time: 0.260 ms

---

### Запрос `i02` (сумма исходящих операций счёта за ноябрь 2026 года)

* Созданный индекс: используется тот же индекс `idx_operation_from_account_created_at ON operation (from_account_id, created_at) INCLUDE (amount)`.

* Почему так: условия `from_account_id = 26573` (равенство) и `created_at` (диапазон) сужают выборку до 2 строк, а секция `INCLUDE (amount)` добавляет значение суммы прямо в листья индекса. Благодаря этому PostgreSQL выполняет `Index Only Scan` (`Heap Fetches: 0`) и вообще не обращается к основной таблице.

* План ДО создания индекса (`51.375 ms`):

      Aggregate  (cost=9674.44..9674.45 rows=1 width=32) (actual time=48.357..51.314 rows=1.00 loops=1)
        ->  Gather  (cost=1000.00..9674.43 rows=1 width=7) (actual time=28.337..51.266 rows=2.00 loops=1)
              ->  Parallel Seq Scan on operation  (cost=0.00..8674.33 rows=1 width=7) (actual time=9.342..10.264 rows=0.67 loops=3)
                    Filter: ((created_at >= '2026-11-01 00:00:00'::timestamp without time zone) AND (created_at < '2026-12-01 00:00:00'::timestamp without time zone) AND (from_account_id = 26573))
                    Rows Removed by Filter: 169386
      Execution Time: 51.375 ms

* План ПОСЛЕ создания индекса (`0.141 ms`, `Index Only Scan`):

      Aggregate  (cost=4.45..4.46 rows=1 width=32) (actual time=0.115..0.115 rows=1.00 loops=1)
        ->  Index Only Scan using idx_operation_from_account_created_at on operation  (cost=0.42..4.45 rows=1 width=7) (actual time=0.092..0.093 rows=2.00 loops=1)
              Index Cond: ((from_account_id = 26573) AND (created_at >= '2026-11-01 00:00:00'::timestamp without time zone) AND (created_at < '2026-12-01 00:00:00'::timestamp without time zone))
              Heap Fetches: 0
      Execution Time: 0.141 ms

---

### Запрос `i03` (очередь операций в статусе `pending` от старых к новым)

* Созданный индекс:

      CREATE INDEX idx_operation_pending_created_at
          ON operation (created_at)
          WHERE status = 'pending';

* Почему так: из более чем 500 000 операций статус `pending` имеют всего 2 119 записей (менее 0.5% таблицы). Вместо хранения `status` как колонки для всех полумиллиона строк используется частичный индекс (`WHERE status = 'pending'`) по полю `created_at`. Такой индекс занимает минимум места на диске, быстро обновляется (не затрагивается при обычных операциях со статусом `done`), а строки внутри него сразу упорядочены по `created_at`, поэтому узел `Sort` полностью исчезает из плана.

* План ДО создания индекса (`50.784 ms`, полный скан и сортировка):

      Gather Merge  (cost=8655.32..8884.18 rows=1965 width=40) (actual time=47.615..50.641 rows=2119.00 loops=1)
        ->  Sort  (cost=7655.30..7657.34 rows=819 width=40) (actual time=11.092..11.115 rows=706.33 loops=3)
              Sort Key: created_at
              ->  Parallel Seq Scan on operation  (cost=0.00..7615.67 rows=819 width=40) (actual time=0.139..10.925 rows=706.33 loops=3)
                    Filter: (status = 'pending'::text)
                    Rows Removed by Filter: 168680
      Execution Time: 50.784 ms

* План ПОСЛЕ создания индекса (`3.823 ms`, прямое сканирование индекса без сортировки):

      Index Scan using idx_operation_pending_created_at on operation  (cost=0.28..90.31 rows=2202 width=40) (actual time=0.047..3.755 rows=2119.00 loops=1)
      Execution Time: 3.823 ms

---

**2. i04: нужен ли этому запросу индекс? Если да — какой, если нет — почему; подтвердите планом.**

Отдельный индекс для запроса `i04` не нужен.

* Почему не нужен: запрос выбирает все переводы (`kind = 'transfer'`) за целый месяц (ноябрь 2026 года). Из 508 160 записей в таблице он забирает 41 010 строк (почти 10% всей таблицы), причём эти строки разбросаны по всем страницам таблицы, а также требует вычисления выражения `created_at::date` для группировки и сортировки по дням. При такой низкой селективности чтение через обычный B-tree индекс потребовало бы десятков тысяч случайных обращений к страницам таблицы, что оказалось бы не выгоднее последовательного чтения (`Parallel Seq Scan`), но при этом лишний индекс замедлял бы каждую вставку новых операций в базу.

* Подтверждение планом (`EXPLAIN ANALYZE`):

      GroupAggregate  (cost=10698.88..15473.28 rows=34203 width=44) (actual time=150.310..156.470 rows=30.00 loops=1)
        Group Key: ((created_at)::date)
        ->  Gather Merge  (cost=10698.88..14702.42 rows=34375 width=11) (actual time=150.041..153.117 rows=41010.00 loops=1)
              ->  Sort  (cost=9698.86..9734.67 rows=14323 width=11) (actual time=13.147..13.526 rows=13670.00 loops=3)
                    Sort Key: ((created_at)::date)
                    ->  Parallel Seq Scan on operation  (cost=0.00..8710.14 rows=14323 width=11) (actual time=10.334..12.157 rows=13670.00 loops=3)
                          Filter: ((created_at >= '2026-11-01 00:00:00'::timestamp without time zone) AND (created_at < '2026-12-01 00:00:00'::timestamp without time zone) AND (kind = 'transfer'::text))
                          Rows Removed by Filter: 155717
      Execution Time: 156.690 ms

---

**3. Почему на большой рабочей базе индексы создают с CONCURRENTLY и чем лишний индекс вредит записи?**

* Зачем нужен `CONCURRENTLY`: обычный `CREATE INDEX` накладывает на таблицу блокировку `SHARE`, которая запрещает любые изменения данных (`INSERT`, `UPDATE`, `DELETE`) до тех пор, пока индекс не построится целиком. На большой рабочей базе построение индекса может занимать минуты или часы - всё это время переводы и операции пользователей будут «висеть» в ожидании. Опция `CREATE INDEX CONCURRENTLY` строит индекс в несколько проходов без блокировки записи, позволяя базе продолжать обслуживать клиентов в штатном режиме.

* Чем лишний индекс вредит записи:
  1. Замедление `INSERT`, `UPDATE` и `DELETE`: при добавлении или удалении строки PostgreSQL обязан обновить не только саму таблицу, но и каждый индекс на ней. При `UPDATE` индексируемых колонок приходится заново вносить записи во все B-tree деревья.
  2. Дополнительная нагрузка на диск, WAL и оперативную память: каждый индекс занимает место на диске, увеличивает объём журнала предзаписи (WAL) и конкурирует за кэш оперативной памяти (`shared_buffers`), вытесняя из него действительно нужные данные и полезные индексы.