-- ЛР №5. Производительность
-- Создание индексов для ускорения запросов к базе службы поддержки


-- 1. Индекс для поиска заявки по заголовку
-- CREATE INDEX создаёт индекс для поиска строк без полного просмотра таблицы
-- IF NOT EXISTS предотвращает ошибку, если индекс с таким именем уже существует
-- По умолчанию PostgreSQL использует B-tree (B-дерево)
CREATE INDEX IF NOT EXISTS idx_tickets_title
ON tickets (title);


-- 2. Составной индекс для поиска заявок клиента по приоритету
-- Составной индекс содержит несколько столбцов, порядок которых имеет значение
-- Сначала указываем client_id, затем priority, чтобы искать заявки клиента с нужным приоритетом
-- Индекс также позволяет выполнять поиск только по первому столбцу client_id
CREATE INDEX IF NOT EXISTS idx_tickets_client_priority
ON tickets (client_id, priority);


-- 3. Индексы на внешних ключах
-- PostgreSQL не создаёт индексы на внешних ключах автоматически
-- Индексы ускоряют поиск связанных строк при JOIN и проверки при изменении или удалении связанных записей
-- Для tickets.client_id отдельный индекс не нужен, так как с него начинается составной индекс
CREATE INDEX IF NOT EXISTS idx_tickets_employee
ON tickets (employee_id);  -- Связь заявки с сотрудником

CREATE INDEX IF NOT EXISTS idx_tickets_category
ON tickets (category_id);  -- Связь заявки с категорией

CREATE INDEX IF NOT EXISTS idx_comments_ticket
ON comments (ticket_id);  -- Связь комментария с заявкой

CREATE INDEX IF NOT EXISTS idx_comments_client
ON comments (client_id);  -- Связь комментария с клиентом

CREATE INDEX IF NOT EXISTS idx_comments_employee
ON comments (employee_id);  -- Связь комментария с сотрудником

-- Первичный ключ ticket_tags состоит из ticket_id и tag_id
-- По ticket_id поиск уже поддерживается индексом первичного ключа
-- Для поиска только по tag_id создаём отдельный индекс
CREATE INDEX IF NOT EXISTS idx_ticket_tags_tag
ON ticket_tags (tag_id);


-- 4. ★ Частичный индекс для закрытых заявок
-- Частичный индекс содержит только строки, удовлетворяющие условию WHERE
-- Закрытых заявок значительно меньше, поэтому индекс занимает мало места
CREATE INDEX IF NOT EXISTS idx_tickets_closed
ON tickets (status)
WHERE status = 'closed';


-- 5. ★ Покрывающий индекс для поиска заявок по дате
-- created_at — ключевой столбец для поиска заявок за определённый период
-- INCLUDE добавляет priority и status в индекс, не используя их как поисковые ключи
-- Если все необходимые столбцы содержатся в индексе, PostgreSQL может использовать Index Only Scan
-- Index Only Scan позволяет получать данные непосредственно из индекса
CREATE INDEX IF NOT EXISTS idx_tickets_date_cover
ON tickets (created_at)
INCLUDE (priority, status);


-- 6. ★★ Полнотекстовый поиск по описанию заявки
-- USING gin задаёт тип индекса GIN (обобщённый инвертированный индекс)
-- GIN позволяет эффективно искать слова внутри текстовых данных
-- to_tsvector преобразует текст в набор лексем (нормализованных форм слов)
-- 'russian' задаёт правила обработки русского языка
CREATE INDEX IF NOT EXISTS idx_tickets_description_fts
ON tickets
USING gin (to_tsvector('russian', description));


-- 7. Подготовка таблицы к проверке индексов
-- VACUUM обновляет карту видимости страниц, необходимую для эффективного Index Only Scan
-- ANALYZE собирает статистику, по которой планировщик выбирает способ выполнения запроса
VACUUM ANALYZE tickets;