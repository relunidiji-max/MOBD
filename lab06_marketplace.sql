-- Лабораторная работа №6
-- Современные возможности PostgreSQL и оптимизация запросов
-- Схема: marketplace (из лабораторных №1–5)
-- СУБД: PostgreSQL 15+
--
-- Скрипт не удаляет таблицы и данные предыдущих лабораторных.
-- Для наглядной демонстрации индексов создаются временные benchmark-таблицы.
-- Временные таблицы автоматически удалятся при закрытии соединения.

SET search_path TO marketplace, public;

-- Удаляем временные таблицы от предыдущего запуска в этом же соединении.
DROP TABLE IF EXISTS pg_temp.lab06_products_benchmark;
DROP TABLE IF EXISTS pg_temp.lab06_jsonb_benchmark;
DROP TABLE IF EXISTS pg_temp.lab06_insert_without_index;
DROP TABLE IF EXISTS pg_temp.lab06_insert_with_index;

-- =========================================================
-- ЗАДАНИЕ 1. JSONB: добавление столбца и заполнение атрибутов
-- =========================================================

ALTER TABLE marketplace.products
ADD COLUMN IF NOT EXISTS attributes JSONB NOT NULL DEFAULT '{}'::jsonb;

-- Заполняем характеристики в зависимости от категории и названия товара.
-- Примеры сделаны для демонстрационных товаров из предыдущих лабораторных.
UPDATE marketplace.products AS p
SET attributes =
    CASE
        WHEN lower(p.product_name) LIKE '%наушник%' THEN
            jsonb_build_object(
                'type', 'electronics',
                'color', 'black',
                'wireless', TRUE,
                'weight_g', 180
            )
        WHEN lower(p.product_name) LIKE '%кабель%' THEN
            jsonb_build_object(
                'type', 'accessory',
                'color', 'black',
                'connector', 'USB-C',
                'length_m', 1
            )
        WHEN lower(p.product_name) LIKE '%sql%'
          OR lower(p.product_name) LIKE '%книг%' THEN
            jsonb_build_object(
                'type', 'book',
                'language', 'Russian',
                'pages', 320,
                'cover', 'soft'
            )
        ELSE
            jsonb_build_object(
                'type', 'other',
                'condition', 'new'
            )
    END
WHERE attributes = '{}'::jsonb;

-- Проверяем заполнение:
SELECT product_id, product_name, attributes
FROM marketplace.products
ORDER BY product_id;


-- =========================================================
-- ЗАДАНИЕ 2. ИЗВЛЕЧЕНИЕ И ФИЛЬТРАЦИЯ JSONB
-- =========================================================

-- Оператор -> возвращает JSON/JSONB.
SELECT
    product_name,
    attributes -> 'color' AS color_json
FROM marketplace.products;

-- Оператор ->> возвращает обычный текст.
SELECT
    product_name,
    attributes ->> 'color' AS color_text
FROM marketplace.products;

-- Оператор @> проверяет, содержит ли JSONB указанный фрагмент.
SELECT product_id, product_name, attributes
FROM marketplace.products
WHERE attributes @> '{"color": "black"}'::jsonb;

-- Оператор ? проверяет наличие ключа.
SELECT product_name
FROM marketplace.products
WHERE attributes ? 'wireless';

-- Оператор #>> извлекает текст по пути.
-- Например, из вложенного объекта {"dimensions":{"width":10}}:
-- attributes #>> '{dimensions,width}'


-- =========================================================
-- ЗАДАНИЕ 3. ПЛАНЫ ЗАПРОСОВ ДО СОЗДАНИЯ ИНДЕКСОВ
-- =========================================================
-- EXPLAIN ANALYZE реально выполняет SELECT и показывает
-- фактическое время, количество строк и выбранный план.
-- На маленьких таблицах PostgreSQL может предпочесть Seq Scan:
-- это нормально, потому что чтение всей небольшой таблицы дешевле индекса.

ANALYZE marketplace.products;
ANALYZE marketplace.orders;
ANALYZE marketplace.order_items;
ANALYZE marketplace.reviews;

-- Запрос 1: поиск товаров по категории и диапазону цены.
EXPLAIN (ANALYZE, BUFFERS)
SELECT product_id, product_name, price
FROM marketplace.products
WHERE category_id = 1
  AND price < 3000;

-- Запрос 2: история заказов конкретного пользователя.
EXPLAIN (ANALYZE, BUFFERS)
SELECT order_id, order_date, status, total_amount
FROM marketplace.orders
WHERE user_id = 3
ORDER BY order_date DESC;

-- Запрос 3: отзывы по товару.
EXPLAIN (ANALYZE, BUFFERS)
SELECT product_id, AVG(rating), COUNT(*)
FROM marketplace.reviews
WHERE product_id = 1
GROUP BY product_id;


-- =========================================================
-- ЗАДАНИЕ 4. B-TREE ИНДЕКСЫ И СРАВНЕНИЕ ПЛАНОВ
-- =========================================================
-- Сначала создаём индексы под условия и сортировку запросов выше.

CREATE INDEX IF NOT EXISTS idx_products_category_price_lab06
ON marketplace.products (category_id, price);

CREATE INDEX IF NOT EXISTS idx_orders_user_date_lab06
ON marketplace.orders (user_id, order_date DESC);

CREATE INDEX IF NOT EXISTS idx_reviews_product_lab06
ON marketplace.reviews (product_id);

-- Обновляем статистику после создания индексов.
ANALYZE marketplace.products;
ANALYZE marketplace.orders;
ANALYZE marketplace.reviews;

-- Повторяем те же запросы и сравниваем планы.
EXPLAIN (ANALYZE, BUFFERS)
SELECT product_id, product_name, price
FROM marketplace.products
WHERE category_id = 1
  AND price < 3000;

EXPLAIN (ANALYZE, BUFFERS)
SELECT order_id, order_date, status, total_amount
FROM marketplace.orders
WHERE user_id = 3
ORDER BY order_date DESC;

EXPLAIN (ANALYZE, BUFFERS)
SELECT product_id, AVG(rating), COUNT(*)
FROM marketplace.reviews
WHERE product_id = 1
GROUP BY product_id;

-- Важно для защиты:
-- Индекс не обязан использоваться на маленькой таблице.
-- Планировщик сравнивает оценочную стоимость разных планов.
-- Чтобы наглядно увидеть B-tree Index Scan на большом наборе,
-- ниже создаётся отдельная временная тестовая таблица.


-- =========================================================
-- ДОПОЛНИТЕЛЬНЫЙ БЕНЧМАРК B-TREE НА БОЛЬШОМ НАБОРЕ
-- =========================================================

CREATE TEMP TABLE lab06_products_benchmark (
    product_id BIGINT,
    category_id INTEGER,
    price NUMERIC(12,2),
    product_name TEXT
);

INSERT INTO lab06_products_benchmark
    (product_id, category_id, price, product_name)
SELECT
    g,
    (g % 20) + 1,
    ((g % 10000) + 100)::NUMERIC(12,2),
    'Тестовый товар ' || g
FROM generate_series(1, 50000) AS g;

ANALYZE lab06_products_benchmark;

-- План до индекса.
EXPLAIN (ANALYZE, BUFFERS)
SELECT product_id, product_name, price
FROM lab06_products_benchmark
WHERE category_id = 7
  AND price < 500;

-- Добавляем составной B-tree индекс.
CREATE INDEX idx_lab06_benchmark_category_price
ON lab06_products_benchmark (category_id, price);

ANALYZE lab06_products_benchmark;

-- План после индекса.
EXPLAIN (ANALYZE, BUFFERS)
SELECT product_id, product_name, price
FROM lab06_products_benchmark
WHERE category_id = 7
  AND price < 500;

-- Здесь на достаточно большом наборе данных индекс обычно
-- становится выгоднее последовательного чтения.


-- =========================================================
-- ЗАДАНИЕ 5. GIN-ИНДЕКС ДЛЯ JSONB
-- =========================================================

-- Индекс на реальной таблице товаров.
CREATE INDEX IF NOT EXISTS idx_products_attributes_gin_lab06
ON marketplace.products USING GIN (attributes);

ANALYZE marketplace.products;

-- Проверяем поиск по фрагменту JSONB.
EXPLAIN (ANALYZE, BUFFERS)
SELECT product_id, product_name
FROM marketplace.products
WHERE attributes @> '{"color": "black"}'::jsonb;

-- На небольшой marketplace таблице планировщик может выбрать Seq Scan.
-- Чтобы показать работу GIN на достаточно большом объёме данных,
-- используем отдельную временную таблицу с теми же JSONB-атрибутами.

CREATE TEMP TABLE lab06_jsonb_benchmark (
    product_id BIGINT,
    attributes JSONB
);

INSERT INTO lab06_jsonb_benchmark (product_id, attributes)
SELECT
    g,
    jsonb_build_object(
        'color',
        CASE WHEN g % 100 = 0 THEN 'black' ELSE 'white' END,
        'type',
        CASE WHEN g % 2 = 0 THEN 'electronics' ELSE 'accessory' END,
        'wireless',
        (g % 3 = 0)
    )
FROM generate_series(1, 50000) AS g;

ANALYZE lab06_jsonb_benchmark;

-- План поиска до GIN.
EXPLAIN (ANALYZE, BUFFERS)
SELECT product_id
FROM lab06_jsonb_benchmark
WHERE attributes @> '{"color": "black"}'::jsonb;

-- Создаём GIN-индекс.
CREATE INDEX idx_lab06_jsonb_benchmark_gin
ON lab06_jsonb_benchmark USING GIN (attributes);

ANALYZE lab06_jsonb_benchmark;

-- Повторяем запрос после GIN.
EXPLAIN (ANALYZE, BUFFERS)
SELECT product_id
FROM lab06_jsonb_benchmark
WHERE attributes @> '{"color": "black"}'::jsonb;

-- В плане может появиться Bitmap Index Scan и Bitmap Heap Scan.
-- Это нормальный способ применения GIN-индекса PostgreSQL.


-- =========================================================
-- ЗАДАНИЕ 6. ЦЕНА ИНДЕКСОВ: СРАВНЕНИЕ МАССОВОЙ ВСТАВКИ
-- =========================================================
-- Две временные таблицы одинаковой структуры:
-- первая без индексов, вторая с индексом.
-- EXPLAIN ANALYZE для INSERT показывает фактическое время вставки.
-- Запускайте каждый INSERT один раз для честного сравнения.

CREATE TEMP TABLE lab06_insert_without_index (
    id BIGINT,
    category_id INTEGER,
    price NUMERIC(12,2),
    attributes JSONB
);

CREATE TEMP TABLE lab06_insert_with_index (
    id BIGINT,
    category_id INTEGER,
    price NUMERIC(12,2),
    attributes JSONB
);

CREATE INDEX idx_lab06_insert_category
ON lab06_insert_with_index (category_id);

-- Вставка без индекса.
EXPLAIN (ANALYZE, BUFFERS)
INSERT INTO lab06_insert_without_index (id, category_id, price, attributes)
SELECT
    g,
    (g % 100) + 1,
    (g % 10000)::NUMERIC(12,2),
    jsonb_build_object('color', CASE WHEN g % 2 = 0 THEN 'black' ELSE 'white' END)
FROM generate_series(1, 50000) AS g;

-- Вставка с индексом.
EXPLAIN (ANALYZE, BUFFERS)
INSERT INTO lab06_insert_with_index (id, category_id, price, attributes)
SELECT
    g,
    (g % 100) + 1,
    (g % 10000)::NUMERIC(12,2),
    jsonb_build_object('color', CASE WHEN g % 2 = 0 THEN 'black' ELSE 'white' END)
FROM generate_series(1, 50000) AS g;

-- Сравните фактическое Execution Time у двух INSERT.
-- Вариант с индексом обычно медленнее, так как PostgreSQL
-- должен дополнительно обновлять индекс при вставке каждой строки.
-- Конкретные значения зависят от компьютера, нагрузки и кэша.


-- =========================================================
-- ЗАДАНИЕ 7. ИТОГОВАЯ ИНФОРМАЦИЯ ОБ ИНДЕКСАХ
-- =========================================================

-- Посмотреть созданные индексы таблиц marketplace:
SELECT
    schemaname,
    tablename,
    indexname,
    indexdef
FROM pg_indexes
WHERE schemaname = 'marketplace'
ORDER BY tablename, indexname;

-- Посмотреть размеры основных таблиц и их индексов:
SELECT
    relname AS table_name,
    pg_size_pretty(pg_total_relation_size(oid)) AS total_size
FROM pg_class
WHERE relnamespace = 'marketplace'::regnamespace
  AND relkind = 'r'
ORDER BY pg_total_relation_size(oid) DESC;

-- Очистка временных таблиц вручную не требуется:
-- они удаляются при завершении текущего соединения.
