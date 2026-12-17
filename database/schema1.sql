-- =====================================================================
-- schema.sql: фінальна схема аналітичної бази (7 таблиць + безпечні view)
-- Запуск у DBeaver: File -> Open File -> цей файл -> Alt+X (виконати весь скрипт)
-- УВАГА: скрипт видаляє старі таблиці та дані й створює все з нуля.
-- =====================================================================

-- 0. Чистий аркуш
DROP VIEW  IF EXISTS deleted_reviews_log, sessions_full, reviews_full, users_public, session_summary;
DROP TABLE IF EXISTS events, reviews, sessions, staff, establishments, cities, users CASCADE;
DROP TYPE  IF EXISTS user_role, establishment_type, staff_position,
                     device_type, traffic_source, ab_variant, event_type;

-- 1. ENUM-типи (значення лише зі списку; захист від одруківок)
CREATE TYPE user_role          AS ENUM ('user', 'admin');
CREATE TYPE establishment_type AS ENUM ('restaurant', 'hospital', 'supermarket');
CREATE TYPE staff_position     AS ENUM ('waiter', 'doctor', 'cashier', 'administrator');
CREATE TYPE device_type        AS ENUM ('desktop', 'mobile');
CREATE TYPE traffic_source     AS ENUM ('google', 'direct', 'social', 'referral');
CREATE TYPE ab_variant         AS ENUM ('A', 'B');
CREATE TYPE event_type         AS ENUM ('view_establishment', 'click_leave_review',
                                        'submit_review', 'delete_review');

-- 2. users
CREATE TABLE users (
    id          SERIAL PRIMARY KEY,
    first_name  VARCHAR(50)  NOT NULL,
    last_name   VARCHAR(50)  NOT NULL,
    email       VARCHAR(255) NOT NULL UNIQUE,
    password    VARCHAR(255) NOT NULL,
    role        user_role    NOT NULL DEFAULT 'user',
    date_joined TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- 3. cities
CREATE TABLE cities (
    id   SERIAL PRIMARY KEY,
    name VARCHAR(100) NOT NULL UNIQUE
);

-- 4. establishments
CREATE TABLE establishments (
    id      SERIAL PRIMARY KEY,
    city_id INT NOT NULL REFERENCES cities(id) ON DELETE RESTRICT,
    type    establishment_type NOT NULL,
    name    VARCHAR(150) NOT NULL,
    address VARCHAR(255) NOT NULL,
    CONSTRAINT uq_establishment UNIQUE (name, city_id, address)
);

-- 5. staff
CREATE TABLE staff (
    id               SERIAL PRIMARY KEY,
    establishment_id INT NOT NULL REFERENCES establishments(id) ON DELETE CASCADE,
    full_name        VARCHAR(100)   NOT NULL,
    position         staff_position NOT NULL
);

-- 6. sessions (створюється ДО reviews, бо reviews на неї посилається)
--    Тут усі візити: і з відгуком, і без. Зв'язок з відгуками йде через reviews.session_id
CREATE TABLE sessions (
    id             SERIAL PRIMARY KEY,
    visitor_id     UUID           NOT NULL,
    user_id        INT            REFERENCES users(id) ON DELETE SET NULL,  -- NULL = гість
    started_at     TIMESTAMP      NOT NULL DEFAULT CURRENT_TIMESTAMP,
    ended_at       TIMESTAMP,
    device_type    device_type    NOT NULL DEFAULT 'desktop',
    traffic_source traffic_source NOT NULL DEFAULT 'direct',
    ab_variant     ab_variant,                                              -- NULL = не в тесті
    CONSTRAINT chk_session_time CHECK (ended_at IS NULL OR ended_at >= started_at)
);

-- 7. reviews
CREATE TABLE reviews (
    id               SERIAL PRIMARY KEY,
    user_id          INT NOT NULL REFERENCES users(id)          ON DELETE CASCADE,
    establishment_id INT NOT NULL REFERENCES establishments(id) ON DELETE RESTRICT,
    staff_id         INT          REFERENCES staff(id)          ON DELETE SET NULL,
    session_id       INT          REFERENCES sessions(id)       ON DELETE SET NULL,
    staff_rating     SMALLINT NOT NULL CHECK (staff_rating    BETWEEN 1 AND 5),
    specific_rating  SMALLINT NOT NULL CHECK (specific_rating BETWEEN 1 AND 5),
    overall_rating   SMALLINT NOT NULL CHECK (overall_rating  BETWEEN 1 AND 5),
    comment_text     VARCHAR(200) CHECK (comment_text IS NULL OR char_length(comment_text) >= 5),
    created_at       TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- 8. events: одна дія користувача = один рядок (воронка + журнал видалень)
CREATE TABLE events (
    id               BIGSERIAL PRIMARY KEY,
    session_id       INT NOT NULL REFERENCES sessions(id) ON DELETE CASCADE,
    event_type       event_type NOT NULL,
    establishment_id INT REFERENCES establishments(id) ON DELETE SET NULL,
    -- review_id СВІДОМО БЕЗ FOREIGN KEY: після Hard Delete відгуку його id має лишитись у журналі
    review_id        INT,
    created_at       TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    staff_id         INT REFERENCES staff(id) ON DELETE SET NULL,
    -- review_id обов'язковий для submit_review / delete_review і заборонений для інших подій
    CONSTRAINT chk_events_review_id CHECK (
        (event_type IN ('submit_review', 'delete_review') AND review_id IS NOT NULL)
     OR (event_type NOT IN ('submit_review', 'delete_review') AND review_id IS NULL))
);

-- 9. Індекси (прискорюють JOIN і фільтри за часом)
CREATE INDEX idx_sessions_visitor ON sessions(visitor_id);
CREATE INDEX idx_sessions_user    ON sessions(user_id);
CREATE INDEX idx_sessions_started ON sessions(started_at);
CREATE INDEX idx_reviews_session  ON reviews(session_id);
CREATE INDEX idx_reviews_estab    ON reviews(establishment_id);
CREATE INDEX idx_reviews_user     ON reviews(user_id);
CREATE INDEX idx_reviews_created  ON reviews(created_at);
CREATE INDEX idx_staff_estab      ON staff(establishment_id);
CREATE INDEX idx_events_session   ON events(session_id);
CREATE INDEX idx_events_type_time ON events(event_type, created_at);
CREATE INDEX idx_events_review    ON events(review_id);
CREATE INDEX idx_events_estab     ON events(establishment_id);

-- =====================================================================
-- 10. БЕЗПЕЧНІ VIEW: "загальні таблиці" для аналізу БЕЗ паролів і email
--     Для аналізу й дашбордів використовуй ЛИШЕ їх, а не таблицю users.
-- =====================================================================

-- 10.1 Користувачі без email і пароля
CREATE VIEW users_public AS
SELECT id, first_name, last_name, role, date_joined
FROM users;

-- 10.2 Один рядок = один ІСНУЮЧИЙ відгук, з усім контекстом
CREATE VIEW reviews_full AS
SELECT r.id                          AS review_id,
       r.created_at,
       r.overall_rating,
       r.staff_rating,
       r.specific_rating,
       r.comment_text,
       (r.comment_text IS NOT NULL)  AS has_comment,
       char_length(r.comment_text)   AS comment_length,
       u.id                          AS user_id,
       u.date_joined                 AS user_joined_at,
       e.id                          AS establishment_id,
       e.name                        AS establishment_name,
       e.type                        AS establishment_type,
       e.address                     AS establishment_address,
       c.id                          AS city_id,
       c.name                        AS city,
       st.id                         AS staff_id,
       st.full_name                  AS staff_name,
       st.position                   AS staff_position,
       s.id                          AS session_id,
       s.visitor_id,
       s.started_at                  AS session_started_at,
       s.device_type,
       s.traffic_source,
       s.ab_variant
FROM reviews r
JOIN users u          ON u.id = r.user_id
JOIN establishments e ON e.id = r.establishment_id
JOIN cities c         ON c.id = e.city_id
LEFT JOIN staff st    ON st.id = r.staff_id
LEFT JOIN sessions s  ON s.id = r.session_id;

-- 10.3 Один рядок = одна сесія, з кроками воронки (рахується з events)
CREATE VIEW sessions_full AS
SELECT s.id                          AS session_id,
       s.visitor_id,
       s.user_id,
       u.role                        AS user_role,
       u.date_joined                 AS user_joined_at,
       s.started_at,
       s.ended_at,
       EXTRACT(EPOCH FROM (s.ended_at - s.started_at))::INT AS duration_sec,
       s.device_type,
       s.traffic_source,
       s.ab_variant,
       COALESCE(ev.views, 0)         AS views_count,
       COALESCE(ev.views, 0)   > 0   AS viewed_establishment,
       COALESCE(ev.clicks, 0)  > 0   AS clicked_leave_review,
       COALESCE(ev.submits, 0) > 0   AS submitted_review,
       COALESCE(ev.deletes, 0) > 0   AS deleted_review
FROM sessions s
LEFT JOIN users u ON u.id = s.user_id
LEFT JOIN (SELECT session_id,
                  COUNT(*) FILTER (WHERE event_type = 'view_establishment') AS views,
                  COUNT(*) FILTER (WHERE event_type = 'click_leave_review') AS clicks,
                  COUNT(*) FILTER (WHERE event_type = 'submit_review')      AS submits,
                  COUNT(*) FILTER (WHERE event_type = 'delete_review')      AS deletes
           FROM events
           GROUP BY session_id) ev ON ev.session_id = s.id;

-- 10.4 Журнал видалених відгуків (для адмінів): id, коли, хто видалив
CREATE VIEW deleted_reviews_log AS
SELECT d.id                          AS event_id,
       d.created_at                  AS deleted_at,
       d.review_id,
       d.establishment_id,
       d.staff_id,
       sub.created_at                AS submitted_at,
       u.id                          AS deleted_by_user_id,
       CASE WHEN u.role = 'admin'    THEN 'admin'
            WHEN u.id IS NOT NULL    THEN 'author'
            ELSE 'unknown' END       AS deleted_by
FROM events d
JOIN sessions s       ON s.id = d.session_id
LEFT JOIN users u     ON u.id = s.user_id
LEFT JOIN events sub  ON sub.review_id = d.review_id AND sub.event_type = 'submit_review'
WHERE d.event_type = 'delete_review';

-- =====================================================================
-- 11. Користувач лише для читання (необов'язково, але правильно для безпеки)
--     Може читати все, КРІМ таблиці users (там email і паролі).
--     Підключення в Tableau/Python: user analytics_reader, password reader_pass
--     Якщо DBeaver видасть помилку на цьому блоці, решта схеми вже створена.
-- =====================================================================
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'analytics_reader') THEN
        CREATE ROLE analytics_reader LOGIN PASSWORD 'reader_pass';
    END IF;
END
$$;

GRANT USAGE ON SCHEMA public TO analytics_reader;
GRANT SELECT ON cities, establishments, staff, sessions, reviews, events,
                users_public, reviews_full, sessions_full, deleted_reviews_log
      TO analytics_reader;
