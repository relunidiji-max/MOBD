-- ============================================================
-- ИТОГОВЫЙ ПРОЕКТ. ЛАБОРАТОРНАЯ РАБОТА №7
-- База данных маркетплейса. PostgreSQL 15+
--
-- ВНИМАНИЕ: скрипт полностью пересоздаёт схему marketplace.
-- Все прежние данные в marketplace будут удалены.
-- Запускайте целиком в одном подключении (pgAdmin Query Tool /
-- DBeaver / DataGrip). Перед запуском сохраните нужные данные.
-- ============================================================

BEGIN;

DROP SCHEMA IF EXISTS marketplace CASCADE;
CREATE SCHEMA marketplace;
SET search_path TO marketplace, public;

-- ============================================================
-- 1. DDL: РЕЛЯЦИОННАЯ СХЕМА (12 ОСНОВНЫХ ТАБЛИЦ)
-- ============================================================

CREATE TABLE users (
    user_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    full_name VARCHAR(160) NOT NULL,
    email VARCHAR(254) NOT NULL UNIQUE,
    phone VARCHAR(32) UNIQUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CHECK (length(trim(full_name)) > 0)
);

CREATE TABLE sellers (
    seller_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    user_id BIGINT NOT NULL UNIQUE
        REFERENCES users(user_id) ON DELETE RESTRICT ON UPDATE CASCADE,
    store_name VARCHAR(160) NOT NULL UNIQUE,
    description TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CHECK (length(trim(store_name)) > 0)
);

CREATE TABLE categories (
    category_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    parent_id BIGINT REFERENCES categories(category_id)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    category_name VARCHAR(120) NOT NULL,
    UNIQUE (parent_id, category_name),
    CHECK (parent_id IS NULL OR parent_id <> category_id),
    CHECK (length(trim(category_name)) > 0)
);

CREATE TABLE products (
    product_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    seller_id BIGINT NOT NULL REFERENCES sellers(seller_id)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    category_id BIGINT NOT NULL REFERENCES categories(category_id)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    product_name VARCHAR(200) NOT NULL,
    description TEXT,
    price NUMERIC(12,2) NOT NULL CHECK (price >= 0),
    stock_quantity INTEGER NOT NULL DEFAULT 0 CHECK (stock_quantity >= 0),
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    average_rating NUMERIC(3,2) NOT NULL DEFAULT 0
        CHECK (average_rating BETWEEN 0 AND 5),
    attributes JSONB NOT NULL DEFAULT '{}'::jsonb,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CHECK (length(trim(product_name)) > 0)
);

CREATE TABLE addresses (
    address_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    user_id BIGINT NOT NULL REFERENCES users(user_id)
        ON DELETE CASCADE ON UPDATE CASCADE,
    city VARCHAR(100) NOT NULL,
    street VARCHAR(160) NOT NULL,
    house VARCHAR(30) NOT NULL,
    apartment VARCHAR(30),
    postal_code VARCHAR(20),
    is_default BOOLEAN NOT NULL DEFAULT FALSE
);

CREATE TABLE carts (
    cart_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    user_id BIGINT NOT NULL UNIQUE REFERENCES users(user_id)
        ON DELETE CASCADE ON UPDATE CASCADE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE cart_items (
    cart_id BIGINT NOT NULL REFERENCES carts(cart_id)
        ON DELETE CASCADE ON UPDATE CASCADE,
    product_id BIGINT NOT NULL REFERENCES products(product_id)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    quantity INTEGER NOT NULL DEFAULT 1 CHECK (quantity > 0),
    added_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (cart_id, product_id)
);

CREATE TABLE orders (
    order_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    user_id BIGINT NOT NULL REFERENCES users(user_id)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    address_id BIGINT REFERENCES addresses(address_id)
        ON DELETE SET NULL ON UPDATE CASCADE,
    order_date TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    status VARCHAR(20) NOT NULL DEFAULT 'new'
        CHECK (status IN ('new','paid','processing','shipped','delivered','cancelled')),
    total_amount NUMERIC(14,2) NOT NULL DEFAULT 0 CHECK (total_amount >= 0)
);

CREATE TABLE order_items (
    order_id BIGINT NOT NULL REFERENCES orders(order_id)
        ON DELETE CASCADE ON UPDATE CASCADE,
    product_id BIGINT NOT NULL REFERENCES products(product_id)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    quantity INTEGER NOT NULL CHECK (quantity > 0),
    unit_price NUMERIC(12,2) NOT NULL CHECK (unit_price >= 0),
    PRIMARY KEY (order_id, product_id)
);

CREATE TABLE payments (
    payment_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    order_id BIGINT NOT NULL REFERENCES orders(order_id)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    amount NUMERIC(14,2) NOT NULL CHECK (amount > 0),
    payment_method VARCHAR(30) NOT NULL
        CHECK (payment_method IN ('card','sbp','cash','wallet')),
    status VARCHAR(20) NOT NULL DEFAULT 'pending'
        CHECK (status IN ('pending','succeeded','failed','refunded')),
    paid_at TIMESTAMPTZ
);

CREATE TABLE reviews (
    review_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    user_id BIGINT NOT NULL REFERENCES users(user_id)
        ON DELETE CASCADE ON UPDATE CASCADE,
    product_id BIGINT NOT NULL REFERENCES products(product_id)
        ON DELETE CASCADE ON UPDATE CASCADE,
    rating SMALLINT NOT NULL CHECK (rating BETWEEN 1 AND 5),
    review_text TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE (user_id, product_id)
);

CREATE TABLE deliveries (
    delivery_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    order_id BIGINT NOT NULL UNIQUE REFERENCES orders(order_id)
        ON DELETE CASCADE ON UPDATE CASCADE,
    delivery_status VARCHAR(20) NOT NULL DEFAULT 'pending'
        CHECK (delivery_status IN ('pending','packed','in_transit','delivered','returned')),
    shipped_at TIMESTAMPTZ,
    delivered_at TIMESTAMPTZ,
    tracking_code VARCHAR(80) UNIQUE,
    CHECK (delivered_at IS NULL OR shipped_at IS NOT NULL)
);

-- ============================================================
-- 2. НАПОЛНЕНИЕ СОГЛАСОВАННЫМИ ДАННЫМИ
-- Данные синтетические, но связи между таблицами настоящие.
-- ============================================================

INSERT INTO users (full_name, email, phone)
SELECT
    'Пользователь ' || g,
    'user' || g || '@marketplace.example',
    '+7999' || lpad(g::text, 7, '0')
FROM generate_series(1, 100) AS g;

INSERT INTO sellers (user_id, store_name, description)
SELECT g, 'Магазин ' || g, 'Магазин маркетплейса №' || g
FROM generate_series(1, 20) AS g;

INSERT INTO categories (category_name)
VALUES ('Электроника'), ('Книги'), ('Одежда'), ('Дом и сад');

INSERT INTO categories (parent_id, category_name)
SELECT c.category_id, v.child_name
FROM (VALUES
    ('Электроника', 'Смартфоны'),
    ('Электроника', 'Аксессуары'),
    ('Книги', 'Учебная литература'),
    ('Одежда', 'Обувь')
) AS v(parent_name, child_name)
JOIN categories c ON c.category_name = v.parent_name;

INSERT INTO addresses (user_id, city, street, house, apartment, postal_code, is_default)
SELECT
    g,
    CASE WHEN g % 3 = 0 THEN 'Санкт-Петербург' ELSE 'Москва' END,
    'Улица ' || g,
    (g % 50 + 1)::text,
    (g % 100 + 1)::text,
    '10' || lpad(g::text, 4, '0'),
    TRUE
FROM generate_series(1, 100) AS g;

INSERT INTO carts (user_id)
SELECT user_id FROM users;

-- 500 товаров в 20 магазинах и 8 категориях.
INSERT INTO products
    (seller_id, category_id, product_name, description, price,
     stock_quantity, is_active, attributes)
SELECT
    ((g - 1) % 20) + 1,
    c.category_id,
    CASE
        WHEN g % 4 = 0 THEN 'Наушники модель ' || g
        WHEN g % 4 = 1 THEN 'Книга ' || g
        WHEN g % 4 = 2 THEN 'Куртка ' || g
        ELSE 'Товар для дома ' || g
    END,
    'Описание товара №' || g,
    (300 + (g % 20000))::NUMERIC(12,2),
    10 + (g % 100),
    (g % 17 <> 0),
    jsonb_build_object(
        'color', CASE WHEN g % 2 = 0 THEN 'black' ELSE 'white' END,
        'weight_grams', 100 + (g % 5000),
        'warranty_months', (g % 24) + 1,
        'featured', (g % 10 = 0)
    )
FROM generate_series(1, 500) AS g
JOIN categories c ON c.category_name =
    CASE g % 8
        WHEN 0 THEN 'Аксессуары'
        WHEN 1 THEN 'Смартфоны'
        WHEN 2 THEN 'Учебная литература'
        WHEN 3 THEN 'Обувь'
        WHEN 4 THEN 'Электроника'
        WHEN 5 THEN 'Книги'
        WHEN 6 THEN 'Одежда'
        ELSE 'Дом и сад'
    END;

-- Корзины: до двух товаров в каждой.
INSERT INTO cart_items (cart_id, product_id, quantity)
SELECT c.cart_id, p.product_id, 1 + (c.cart_id % 3)
FROM carts c
JOIN products p ON p.product_id = ((c.cart_id - 1) % 500) + 1;

-- 1000 заказов.
INSERT INTO orders (user_id, address_id, order_date, status)
SELECT
    ((g - 1) % 100) + 1,
    ((g - 1) % 100) + 1,
    CURRENT_TIMESTAMP - (g || ' hours')::interval,
    CASE
        WHEN g % 10 = 0 THEN 'cancelled'
        WHEN g % 4 = 0 THEN 'delivered'
        WHEN g % 4 = 1 THEN 'paid'
        WHEN g % 4 = 2 THEN 'processing'
        ELSE 'new'
    END
FROM generate_series(1, 1000) AS g;

-- В каждом заказе две позиции; цена фиксируется на момент заказа.
INSERT INTO order_items (order_id, product_id, quantity, unit_price)
SELECT
    o.order_id,
    p.product_id,
    1 + (o.order_id % 3),
    p.price
FROM orders o
JOIN products p ON p.product_id = ((o.order_id - 1) % 500) + 1
UNION ALL
SELECT
    o.order_id,
    p.product_id,
    1,
    p.price
FROM orders o
JOIN products p ON p.product_id = (o.order_id % 500) + 1;

UPDATE orders o
SET total_amount = x.order_total
FROM (
    SELECT order_id, SUM(quantity * unit_price) AS order_total
    FROM order_items
    GROUP BY order_id
) x
WHERE x.order_id = o.order_id;

INSERT INTO payments (order_id, amount, payment_method, status, paid_at)
SELECT
    o.order_id,
    o.total_amount,
    CASE WHEN o.order_id % 2 = 0 THEN 'card' ELSE 'sbp' END,
    CASE WHEN o.status = 'cancelled' THEN 'failed'
         WHEN o.status = 'new' THEN 'pending'
         ELSE 'succeeded' END,
    CASE WHEN o.status IN ('paid','processing','shipped','delivered')
         THEN o.order_date + interval '10 minutes' ELSE NULL END
FROM orders o;

INSERT INTO deliveries (order_id, delivery_status, shipped_at, delivered_at, tracking_code)
SELECT
    o.order_id,
    CASE WHEN o.status = 'delivered' THEN 'delivered'
         WHEN o.status = 'processing' THEN 'packed'
         ELSE 'pending' END,
    CASE WHEN o.status = 'delivered' THEN o.order_date + interval '1 day'
         ELSE NULL END,
    CASE WHEN o.status = 'delivered' THEN o.order_date + interval '3 days'
         ELSE NULL END,
    'TRK-' || lpad(o.order_id::text, 8, '0')
FROM orders o
WHERE o.order_id % 3 <> 0;

-- Отзывы: у пользователя не более одного отзыва на товар.
INSERT INTO reviews (user_id, product_id, rating, review_text, created_at)
SELECT
    ((g - 1) % 100) + 1,
    ((g - 1) % 500) + 1,
    ((g - 1) % 5) + 1,
    'Отзыв покупателя №' || g,
    CURRENT_TIMESTAMP - (g || ' days')::interval
FROM generate_series(1, 500) AS g;

-- ============================================================
-- 3. СЕРВЕРНАЯ ЛОГИКА: АУДИТ И ПЕРЕСЧЁТ РЕЙТИНГА
-- ============================================================

CREATE TABLE product_price_audit (
    audit_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    product_id BIGINT NOT NULL,
    old_price NUMERIC(12,2) NOT NULL,
    new_price NUMERIC(12,2) NOT NULL,
    changed_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    changed_by TEXT NOT NULL DEFAULT CURRENT_USER
);

CREATE OR REPLACE FUNCTION audit_product_price()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF NEW.price IS DISTINCT FROM OLD.price THEN
        INSERT INTO product_price_audit (product_id, old_price, new_price)
        VALUES (OLD.product_id, OLD.price, NEW.price);
    END IF;
    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_product_price_audit
AFTER UPDATE OF price ON products
FOR EACH ROW
EXECUTE FUNCTION audit_product_price();

CREATE OR REPLACE FUNCTION refresh_product_rating()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_product_id BIGINT;
BEGIN
    v_product_id := COALESCE(NEW.product_id, OLD.product_id);

    UPDATE products p
    SET average_rating = COALESCE((
        SELECT ROUND(AVG(r.rating)::numeric, 2)
        FROM reviews r
        WHERE r.product_id = v_product_id
    ), 0)
    WHERE p.product_id = v_product_id;

    IF TG_OP = 'DELETE' THEN
        RETURN OLD;
    END IF;
    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_refresh_product_rating
AFTER INSERT OR UPDATE OR DELETE ON reviews
FOR EACH ROW
EXECUTE FUNCTION refresh_product_rating();

-- Начальный расчёт рейтингов после массовой загрузки отзывов.
UPDATE products p
SET average_rating = COALESCE(x.avg_rating, 0)
FROM (
    SELECT product_id, ROUND(AVG(rating)::numeric, 2) AS avg_rating
    FROM reviews
    GROUP BY product_id
) x
WHERE x.product_id = p.product_id;

-- Транзакционная функция оформления заказа.
-- p_items — JSON-массив вида [{"product_id": 1, "quantity": 2}, ...].
CREATE OR REPLACE FUNCTION place_order(
    p_user_id BIGINT,
    p_address_id BIGINT,
    p_items JSONB
)
RETURNS BIGINT
LANGUAGE plpgsql
AS $$
DECLARE
    v_order_id BIGINT;
    v_item JSONB;
    v_product_id BIGINT;
    v_quantity INTEGER;
    v_price NUMERIC(12,2);
    v_stock INTEGER;
    v_total NUMERIC(14,2) := 0;
BEGIN
    IF p_items IS NULL OR jsonb_typeof(p_items) IS DISTINCT FROM 'array' THEN
        RAISE EXCEPTION 'Список товаров должен быть непустым JSON-массивом';
    END IF;

    IF jsonb_array_length(p_items) = 0 THEN
        RAISE EXCEPTION 'Список товаров должен быть непустым JSON-массивом';
    END IF;

    IF NOT EXISTS (SELECT 1 FROM users WHERE user_id = p_user_id) THEN
        RAISE EXCEPTION 'Пользователь % не найден', p_user_id;
    END IF;

    IF p_address_id IS NOT NULL AND NOT EXISTS (
        SELECT 1 FROM addresses
        WHERE address_id = p_address_id AND user_id = p_user_id
    ) THEN
        RAISE EXCEPTION 'Адрес не принадлежит указанному пользователю';
    END IF;

    INSERT INTO orders (user_id, address_id, status, total_amount)
    VALUES (p_user_id, p_address_id, 'new', 0)
    RETURNING order_id INTO v_order_id;

    FOR v_item IN SELECT value FROM jsonb_array_elements(p_items)
    LOOP
        v_product_id := (v_item ->> 'product_id')::BIGINT;
        v_quantity := (v_item ->> 'quantity')::INTEGER;

        IF v_quantity IS NULL OR v_quantity <= 0 THEN
            RAISE EXCEPTION 'Количество товара должно быть положительным';
        END IF;

        SELECT price, stock_quantity
        INTO v_price, v_stock
        FROM products
        WHERE product_id = v_product_id AND is_active = TRUE
        FOR UPDATE;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'Товар % не найден или неактивен', v_product_id;
        END IF;

        IF v_stock < v_quantity THEN
            RAISE EXCEPTION 'Недостаточно товара % на складе', v_product_id;
        END IF;

        INSERT INTO order_items (order_id, product_id, quantity, unit_price)
        VALUES (v_order_id, v_product_id, v_quantity, v_price);

        UPDATE products
        SET stock_quantity = stock_quantity - v_quantity
        WHERE product_id = v_product_id;

        v_total := v_total + v_price * v_quantity;
    END LOOP;

    UPDATE orders
    SET total_amount = v_total
    WHERE order_id = v_order_id;

    RETURN v_order_id;
END;
$$;

CREATE OR REPLACE FUNCTION seller_revenue(p_seller_id BIGINT)
RETURNS NUMERIC(14,2)
LANGUAGE sql
STABLE
AS $$
    SELECT COALESCE(SUM(oi.quantity * oi.unit_price), 0)::numeric(14,2)
    FROM order_items oi
    JOIN products p ON p.product_id = oi.product_id
    JOIN orders o ON o.order_id = oi.order_id
    WHERE p.seller_id = p_seller_id
      AND o.status <> 'cancelled';
$$;

-- ============================================================
-- 4. АНАЛИТИЧЕСКИЕ ПРЕДСТАВЛЕНИЯ
-- ============================================================

CREATE VIEW v_product_catalog AS
SELECT
    p.product_id,
    p.product_name,
    s.store_name,
    c.category_name,
    p.price,
    p.stock_quantity,
    p.average_rating,
    p.is_active,
    p.attributes
FROM products p
JOIN sellers s ON s.seller_id = p.seller_id
JOIN categories c ON c.category_id = p.category_id;

CREATE VIEW v_monthly_sales AS
SELECT
    date_trunc('month', o.order_date)::date AS sales_month,
    COUNT(DISTINCT o.order_id) AS orders_count,
    SUM(oi.quantity) AS items_sold,
    SUM(oi.quantity * oi.unit_price)::numeric(14,2) AS revenue
FROM orders o
JOIN order_items oi ON oi.order_id = o.order_id
WHERE o.status <> 'cancelled'
GROUP BY date_trunc('month', o.order_date)::date;

CREATE VIEW v_seller_performance AS
SELECT
    s.seller_id,
    s.store_name,
    COUNT(DISTINCT p.product_id) AS products_count,
    COUNT(DISTINCT o.order_id)
        FILTER (WHERE o.status <> 'cancelled') AS orders_count,
    COALESCE(SUM(oi.quantity * oi.unit_price)
        FILTER (WHERE o.status <> 'cancelled'), 0)::numeric(14,2) AS revenue
FROM sellers s
LEFT JOIN products p ON p.seller_id = s.seller_id
LEFT JOIN order_items oi ON oi.product_id = p.product_id
LEFT JOIN orders o ON o.order_id = oi.order_id
GROUP BY s.seller_id, s.store_name;

-- ============================================================
-- 5. ИНДЕКСЫ ДЛЯ КЛЮЧЕВЫХ СЦЕНАРИЕВ
-- ============================================================

CREATE INDEX idx_products_seller_id ON products(seller_id);
CREATE INDEX idx_products_category_price ON products(category_id, price);
CREATE INDEX idx_orders_user_date ON orders(user_id, order_date DESC);
CREATE INDEX idx_orders_status_date ON orders(status, order_date DESC);
CREATE INDEX idx_order_items_product_id ON order_items(product_id);
CREATE INDEX idx_reviews_product_id ON reviews(product_id);
CREATE INDEX idx_categories_parent_id ON categories(parent_id);
CREATE INDEX idx_products_attributes_gin ON products USING GIN(attributes);

ANALYZE;

COMMIT;

-- ============================================================
-- 6. НАБОР SQL-ЗАПРОСОВ ДЛЯ ДЕМОНСТРАЦИИ
-- Выполняйте запросы ниже по отдельности после создания схемы.
-- ============================================================

-- 6.1. Многотабличная выборка: товары, продавцы, категории.
SELECT p.product_id, p.product_name, s.store_name, c.category_name, p.price
FROM products p
JOIN sellers s ON s.seller_id = p.seller_id
JOIN categories c ON c.category_id = p.category_id
WHERE p.is_active
ORDER BY p.price DESC
LIMIT 20;

-- 6.2. Агрегация: выручка по продавцам.
SELECT s.store_name,
       SUM(oi.quantity * oi.unit_price)::numeric(14,2) AS revenue
FROM sellers s
JOIN products p ON p.seller_id = s.seller_id
JOIN order_items oi ON oi.product_id = p.product_id
JOIN orders o ON o.order_id = oi.order_id
WHERE o.status <> 'cancelled'
GROUP BY s.seller_id, s.store_name
ORDER BY revenue DESC;

-- 6.3. Подзапрос: товары дороже средней цены.
SELECT product_id, product_name, price
FROM products
WHERE price > (SELECT AVG(price) FROM products)
ORDER BY price DESC;

-- 6.4. CTE: покупатели с суммой заказов выше 10 000.
WITH customer_totals AS (
    SELECT u.user_id, u.full_name,
           SUM(o.total_amount) AS spent
    FROM users u
    JOIN orders o ON o.user_id = u.user_id
    WHERE o.status <> 'cancelled'
    GROUP BY u.user_id, u.full_name
)
SELECT user_id, full_name, spent
FROM customer_totals
WHERE spent > 10000
ORDER BY spent DESC;

-- 6.5. Оконная функция: ранжирование товаров по выручке внутри категории.
WITH product_sales AS (
    SELECT c.category_name, p.product_id, p.product_name,
           COALESCE(SUM(oi.quantity * oi.unit_price)
               FILTER (WHERE o.order_id IS NOT NULL), 0) AS revenue
    FROM products p
    JOIN categories c ON c.category_id = p.category_id
    LEFT JOIN order_items oi ON oi.product_id = p.product_id
    LEFT JOIN orders o ON o.order_id = oi.order_id AND o.status <> 'cancelled'
    GROUP BY c.category_name, p.product_id, p.product_name
)
SELECT category_name, product_name, revenue,
       DENSE_RANK() OVER (PARTITION BY category_name ORDER BY revenue DESC) AS category_rank
FROM product_sales
ORDER BY category_name, category_rank;

-- 6.6. JSONB: извлечение и фильтрация характеристик.
SELECT product_name,
       attributes -> 'color' AS color_json,
       attributes ->> 'color' AS color_text
FROM products
WHERE attributes @> '{"color":"black"}'::jsonb
ORDER BY product_id
LIMIT 20;

-- 6.7. Отчётные представления.
SELECT * FROM v_monthly_sales ORDER BY sales_month;
SELECT * FROM v_seller_performance ORDER BY revenue DESC;
SELECT * FROM v_product_catalog LIMIT 20;

-- ============================================================
-- 7. EXPLAIN ANALYZE: ПЛАНЫ КЛЮЧЕВЫХ ЗАПРОСОВ
-- Смотрите actual time, rows и тип сканирования.
-- ============================================================

EXPLAIN (ANALYZE, BUFFERS)
SELECT product_id, product_name, price
FROM products
WHERE category_id = 5 AND price BETWEEN 500 AND 5000;

EXPLAIN (ANALYZE, BUFFERS)
SELECT order_id, order_date, total_amount
FROM orders
WHERE user_id = 25
ORDER BY order_date DESC;

EXPLAIN (ANALYZE, BUFFERS)
SELECT product_id, AVG(rating)
FROM reviews
WHERE product_id BETWEEN 10 AND 100
GROUP BY product_id;

EXPLAIN (ANALYZE, BUFFERS)
SELECT product_id, product_name
FROM products
WHERE attributes @> '{"color":"black"}'::jsonb;

-- ============================================================
-- 8. ПРОВЕРКА ТРИГГЕРОВ И ФУНКЦИЙ
-- Эти команды демонстрационные; UPDATE изменит цену товара
-- и создаст запись в product_price_audit.
-- ============================================================

-- Проверка аудита цены:
-- UPDATE products SET price = price + 1 WHERE product_id = 1;
-- SELECT * FROM product_price_audit ORDER BY audit_id DESC;

-- Проверка обновления рейтинга:
-- INSERT INTO reviews(user_id, product_id, rating, review_text)
-- VALUES (100, 1, 5, 'Тестовый отзыв')
-- ON CONFLICT (user_id, product_id)
-- DO UPDATE SET rating = EXCLUDED.rating;
-- SELECT product_id, average_rating FROM products WHERE product_id = 1;

-- Проверка оформления заказа (пример для пользователя 100 и адреса 100):
-- SELECT place_order(100, 100, '[{"product_id": 1, "quantity": 1}]'::jsonb);
-- SELECT * FROM orders ORDER BY order_id DESC LIMIT 1;

-- Проверка функции выручки продавца:
-- SELECT seller_revenue(1);

-- ============================================================
-- 9. СЛОВАРЬ ДАННЫХ И СОСТАВ ОБЪЕКТОВ
-- Основные таблицы: users, sellers, categories, products, addresses,
-- carts, cart_items, orders, order_items, payments, reviews, deliveries.
-- Служебная таблица: product_price_audit.
-- Представления: v_product_catalog, v_monthly_sales,
-- v_seller_performance.
-- Функции: place_order, seller_revenue, audit_product_price,
-- refresh_product_rating.
-- JSONB: products.attributes.
-- Индексы: B-tree для связей/фильтров и GIN для attributes.
-- ============================================================
