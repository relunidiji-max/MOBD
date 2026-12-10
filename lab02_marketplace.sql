-- Лабораторная работа №2
-- Базовые SQL-запросы и фильтрация данных
-- Основа: схема marketplace из лабораторной работы №1
-- СУБД: PostgreSQL 15+
--
-- ВНИМАНИЕ: блок подготовки данных очищает таблицы marketplace
-- и заново заполняет их тестовыми данными. Сохраните нужные данные заранее.

BEGIN;

SET search_path TO marketplace, public;

-- ============================================================
-- ЧАСТЬ 1. ПОДГОТОВКА ТЕСТОВЫХ ДАННЫХ
-- ============================================================

TRUNCATE TABLE
    deliveries, reviews, payments, order_items, orders,
    cart_items, carts, addresses, products, categories,
    sellers, users
RESTART IDENTITY CASCADE;

-- 1. Пользователи
INSERT INTO users (full_name, email, phone)
SELECT
    'Пользователь ' || g,
    'user' || g || '@example.com',
    '+7999' || lpad(g::text, 7, '0')
FROM generate_series(1, 50) AS g;

-- 2. Продавцы: 10 профилей для первых 10 пользователей
INSERT INTO sellers (user_id, store_name, description)
SELECT
    g,
    'Магазин ' || g,
    'Тестовое описание магазина ' || g
FROM generate_series(1, 10) AS g;

-- 3. Категории: сначала корневые, затем дочерние
INSERT INTO categories (category_name)
VALUES
    ('Электроника'),
    ('Книги'),
    ('Одежда'),
    ('Дом и сад');

INSERT INTO categories (parent_id, category_name)
VALUES
    (1, 'Смартфоны'),
    (1, 'Аксессуары'),
    (2, 'Учебная литература'),
    (3, 'Обувь');

-- 4. Адреса: по одному адресу каждому пользователю
INSERT INTO addresses
    (user_id, city, street, house, apartment, postal_code, is_default)
SELECT
    g,
    CASE WHEN g % 3 = 0 THEN 'Санкт-Петербург' ELSE 'Москва' END,
    'Улица ' || g,
    (g + 1)::text,
    (g + 10)::text,
    '10' || lpad(g::text, 4, '0'),
    TRUE
FROM generate_series(1, 50) AS g;

-- 5. Корзины: по одной корзине каждому пользователю
INSERT INTO carts (user_id)
SELECT g
FROM generate_series(1, 50) AS g;

-- 6. Товары: 1200 строк (требование задания — не менее 1000)
INSERT INTO products
    (seller_id, category_id, product_name, description,
     price, stock_quantity, is_active)
SELECT
    ((g - 1) % 10) + 1,
    ((g - 1) % 8) + 1,
    CASE
        WHEN g % 4 = 0 THEN 'Смартфон модель ' || g
        WHEN g % 4 = 1 THEN 'Книга SQL номер ' || g
        WHEN g % 4 = 2 THEN 'Футболка модель ' || g
        ELSE 'Аксессуар номер ' || g
    END,
    CASE WHEN g % 17 = 0 THEN NULL
         ELSE 'Описание тестового товара номер ' || g END,
    (500 + (g % 10000))::numeric(12,2),
    (g % 200),
    (g % 10 <> 0)
FROM generate_series(1, 1200) AS g;

-- 7. Позиции корзин: по 3 товара в каждой корзине
INSERT INTO cart_items (cart_id, product_id, quantity)
SELECT
    c.cart_id,
    ((c.cart_id * 3 + n - 1) % 1200) + 1,
    (n % 4) + 1
FROM carts c
CROSS JOIN generate_series(1, 3) AS gs(n);

-- 8. Заказы: 1200 строк (требование задания — не менее 1000)
INSERT INTO orders (user_id, address_id, order_date, status, total_amount)
SELECT
    ((g - 1) % 50) + 1,
    ((g - 1) % 50) + 1,
    CURRENT_TIMESTAMP - (g || ' hours')::interval,
    CASE
        WHEN g % 5 = 0 THEN 'delivered'
        WHEN g % 5 = 1 THEN 'paid'
        WHEN g % 5 = 2 THEN 'processing'
        WHEN g % 5 = 3 THEN 'shipped'
        ELSE 'new'
    END,
    (1000 + (g % 50000))::numeric(14,2)
FROM generate_series(1, 1200) AS g;

-- 9. Состав заказов: два товара в каждом заказе
INSERT INTO order_items (order_id, product_id, quantity, unit_price)
SELECT
    o.order_id,
    ((o.order_id * 2 + n - 1) % 1200) + 1,
    (n % 3) + 1,
    p.price
FROM orders o
CROSS JOIN generate_series(1, 2) AS gs(n)
JOIN products p
  ON p.product_id = ((o.order_id * 2 + n - 1) % 1200) + 1;

-- 10. Платежи: по одной попытке оплаты на каждый заказ
INSERT INTO payments (order_id, amount, payment_method, status, paid_at)
SELECT
    order_id,
    total_amount,
    CASE
        WHEN order_id % 3 = 0 THEN 'card'
        WHEN order_id % 3 = 1 THEN 'sbp'
        ELSE 'cash'
    END,
    CASE WHEN order_id % 5 = 0 THEN 'pending' ELSE 'succeeded' END,
    CASE WHEN order_id % 5 = 0 THEN NULL
         ELSE order_date + interval '1 hour' END
FROM orders;

-- 11. Отзывы: 500 уникальных пар пользователь-товар
INSERT INTO reviews (user_id, product_id, rating, review_text)
SELECT
    ((g - 1) % 50) + 1,
    g,
    ((g - 1) % 5) + 1,
    CASE WHEN g % 9 = 0 THEN NULL
         ELSE 'Тестовый отзыв о товаре ' || g END
FROM generate_series(1, 500) AS g;

-- 12. Доставки: по одной записи на каждый заказ
INSERT INTO deliveries
    (order_id, delivery_status, shipped_at, delivered_at, tracking_code)
SELECT
    order_id,
    CASE
        WHEN order_id % 4 = 0 THEN 'delivered'
        WHEN order_id % 4 = 1 THEN 'in_transit'
        WHEN order_id % 4 = 2 THEN 'packed'
        ELSE 'pending'
    END,
    CASE WHEN order_id % 4 IN (0, 1)
         THEN order_date + interval '1 day' ELSE NULL END,
    CASE WHEN order_id % 4 = 0
         THEN order_date + interval '3 days' ELSE NULL END,
    'TRACK-' || lpad(order_id::text, 6, '0')
FROM orders;

COMMIT;

-- Проверка количества записей в основных таблицах
SELECT 'users' AS table_name, COUNT(*) AS row_count FROM users
UNION ALL
SELECT 'sellers', COUNT(*) FROM sellers
UNION ALL
SELECT 'categories', COUNT(*) FROM categories
UNION ALL
SELECT 'products', COUNT(*) FROM products
UNION ALL
SELECT 'orders', COUNT(*) FROM orders
UNION ALL
SELECT 'order_items', COUNT(*) FROM order_items;

-- ============================================================
-- ЧАСТЬ 2. ЗАПРОСЫ ПО ТЕХНИЧЕСКОМУ ЗАДАНИЮ
-- ============================================================

-- Запрос 1. DISTINCT и псевдонимы.
-- Выводит уникальные сочетания названия товара и цены.
SELECT DISTINCT
    product_name AS товар,
    price AS цена
FROM products
ORDER BY товар
LIMIT 20;

-- Запрос 2. Несколько условий с AND, OR и скобками.
-- Показывает активные недорогие товары из выбранных категорий
-- либо товары с ценой выше 9000.
SELECT
    product_id,
    product_name,
    price,
    category_id,
    is_active
FROM products
WHERE is_active = TRUE
  AND (
      (category_id IN (1, 2, 5) AND price BETWEEN 500 AND 3000)
      OR price > 9000
  )
ORDER BY price DESC
LIMIT 20;

-- Запрос 3. BETWEEN.
-- Товары в ценовом диапазоне от 1000 до 3000 включительно.
SELECT product_id, product_name, price
FROM products
WHERE price BETWEEN 1000 AND 3000
ORDER BY price;

-- Запрос 4. IN.
-- Товары только из категорий 1, 2 и 5.
SELECT product_id, product_name, category_id
FROM products
WHERE category_id IN (1, 2, 5)
ORDER BY category_id, product_id
LIMIT 20;

-- Запрос 5. LIKE.
-- Названия, начинающиеся со слова «Смартфон».
SELECT product_id, product_name
FROM products
WHERE product_name LIKE 'Смартфон%'
ORDER BY product_id
LIMIT 20;

-- Запрос 6. IS NULL.
-- Товары, у которых отсутствует описание.
SELECT product_id, product_name,
       COALESCE(description, 'нет описания') AS описание
FROM products
WHERE description IS NULL
ORDER BY product_id
LIMIT 20;

-- Запрос 7. ORDER BY по двум столбцам в разных направлениях.
-- Сначала более дорогие товары; при одинаковой цене — по названию А-Я.
SELECT product_id, product_name, price
FROM products
ORDER BY price DESC, product_name ASC
LIMIT 20;

-- Запрос 8. LIMIT и OFFSET.
-- Вторая страница каталога по 20 товаров.
-- Для стабильной пагинации обязательно задаём ORDER BY.
SELECT product_id, product_name, price
FROM products
ORDER BY product_id
LIMIT 20 OFFSET 20;

-- Запрос 9. Пример ILIKE (поиск без учёта регистра).
SELECT product_id, product_name
FROM products
WHERE product_name ILIKE '%sql%'
ORDER BY product_id
LIMIT 20;

-- Запрос 10. Пример LEFT JOIN и NULL для проверки отсутствия оплаты.
-- В этой тестовой базе у каждого заказа есть платёж, поэтому запрос
-- вернёт 0 строк. Он показан как дополнительный пример.
SELECT o.order_id, o.status
FROM orders o
LEFT JOIN payments p ON p.order_id = o.order_id
WHERE p.payment_id IS NULL;

-- Запрос 11. Пример COALESCE.
-- Для отзывов без текста подставляет понятное значение.
SELECT
    review_id,
    rating,
    COALESCE(review_text, 'отзыв без текста') AS текст_отзыва
FROM reviews
ORDER BY review_id
LIMIT 20;

-- Запрос 12. Подсчёт количества заказов по статусам.
SELECT status AS статус, COUNT(*) AS количество
FROM orders
GROUP BY status
ORDER BY количество DESC;

-- Конец лабораторной работы №2.
