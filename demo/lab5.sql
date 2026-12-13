-- ЛР №5. Производительность
-- Сравнение планов и времени выполнения запросов с индексами и без них


-- 1. Проверяем количество заявок после генерации
-- expect: true
-- COUNT(*) подсчитывает все строки таблицы
-- Сравнение >= возвращает true, если в таблице не менее 100 000 заявок
SELECT COUNT(*) >= 100000
FROM tickets;


-- 2. Поиск заявки по заголовку до индексации
-- expect: plan seq
BEGIN;  -- Начинаем транзакцию, чтобы впоследствии восстановить удалённый индекс

DROP INDEX idx_tickets_title;  -- Временно удаляем индекс по заголовку

-- EXPLAIN показывает план выполнения запроса, ANALYZE выполняет запрос и измеряет фактическое время
-- Без индекса ожидаем Seq Scan — последовательное сканирование таблицы
EXPLAIN ANALYZE
SELECT *
FROM tickets
WHERE title = 'Тестовая заявка ЛР5 №50000';

ROLLBACK;  -- Отменяем удаление индекса


-- 3. Поиск заявки по заголовку после индексации
-- expect: plan index
-- Выполняем тот же запрос после восстановления индекса
-- Index Scan находит подходящую запись через индекс и получает остальные данные из таблицы
EXPLAIN ANALYZE
SELECT *
FROM tickets
WHERE title = 'Тестовая заявка ЛР5 №50000';


-- 4. Поиск заявок за последние сутки до индексации
-- expect: plan seq
BEGIN;

DROP INDEX idx_tickets_date_cover;

-- CURRENT_TIMESTAMP возвращает текущее время начала транзакции
-- INTERVAL '1 day' задаёт промежуток в одни сутки
-- Отбираем заявки, созданные не раньше указанного момента
EXPLAIN ANALYZE
SELECT *
FROM tickets
WHERE created_at >= CURRENT_TIMESTAMP - INTERVAL '1 day';

ROLLBACK;


-- 5. Поиск заявок за последние сутки после индексации
-- expect: plan index
-- Индекс по created_at позволяет искать строки по диапазону дат
-- SELECT * запрашивает все столбцы, поэтому необходимо обращаться и к основной таблице
EXPLAIN ANALYZE
SELECT *
FROM tickets
WHERE created_at >= CURRENT_TIMESTAMP - INTERVAL '1 day';


-- 6. Поиск заявок клиента с высоким приоритетом до индексации
-- expect: plan seq
BEGIN;

DROP INDEX idx_tickets_client_priority;

-- AND требует одновременного выполнения обоих условий
-- Без составного индекса ожидаем просмотр таблицы с последующей фильтрацией строк
EXPLAIN ANALYZE
SELECT *
FROM tickets
WHERE client_id = 5
  AND priority = 3;

ROLLBACK;


-- 7. Поиск заявок клиента с высоким приоритетом после индексации
-- expect: plan index
-- Составной индекс позволяет учитывать client_id и priority одновременно
-- Bitmap Index Scan находит подходящие строки через индекс
-- Bitmap Heap Scan получает найденные строки из соответствующих страниц таблицы
EXPLAIN ANALYZE
SELECT *
FROM tickets
WHERE client_id = 5
  AND priority = 3;


-- 8. Случай, когда индекс не помогает
-- expect: plan seq
-- LIKE выполняет поиск текста по шаблону
-- Символ % обозначает любую последовательность символов
-- B-tree не позволяет эффективно искать произвольную подстроку в середине текста
-- Индекс существует, но PostgreSQL выбирает последовательное сканирование
EXPLAIN ANALYZE
SELECT *
FROM tickets
WHERE title LIKE '%50000%';


-- 9. ★ Проверка частичного индекса
-- expect: plan idx_tickets_closed
-- Частичный индекс содержит только закрытые заявки
-- Условие WHERE совпадает с условием создания индекса
-- Поэтому PostgreSQL может искать строки в небольшом частичном индексе
EXPLAIN ANALYZE
SELECT *
FROM tickets
WHERE status = 'closed';


-- 10. ★ Проверка покрывающего индекса
-- expect: plan only
-- Все запрашиваемые столбцы содержатся в idx_tickets_date_cover
-- created_at — ключевой столбец, priority и status добавлены через INCLUDE
-- Index Only Scan позволяет получать значения непосредственно из индекса
-- Heap Fetches показывает количество дополнительных обращений к основной таблице для проверки видимости строк
EXPLAIN ANALYZE
SELECT created_at, priority, status
FROM tickets
WHERE created_at >= CURRENT_TIMESTAMP - INTERVAL '1 day';


-- 11. ★★ Полнотекстовый поиск с GIN-индексом
-- expect: plan index
-- to_tsvector преобразует описание заявки в набор лексем
-- plainto_tsquery преобразует поисковый текст в полнотекстовый запрос
-- Оператор @@ проверяет соответствие текста поисковому запросу
-- Конфигурация russian учитывает особенности русского языка
EXPLAIN ANALYZE
SELECT *
FROM tickets
WHERE to_tsvector('russian', description)
      @@ plainto_tsquery('russian', 'синхронизация');


-- 12. ★★ Сравнение полнотекстового поиска с LIKE
-- expect: plan seq
-- LIKE ищет подстроку, а не нормализованные формы слов
-- Используем основу слова "синхронизац", чтобы найти нужные тестовые заявки
-- GIN-индекс по to_tsvector не предназначен для такого условия LIKE
EXPLAIN ANALYZE
SELECT *
FROM tickets
WHERE description LIKE '%синхронизац%';


-- 13. Проверяем размеры таблицы и всех её индексов
-- expect: rows
-- pg_table_size возвращает размер таблицы без её индексов в байтах
-- pg_indexes_size возвращает суммарный размер индексов таблицы
-- pg_total_relation_size возвращает общий размер таблицы вместе с индексами
-- pg_size_pretty преобразует байты в удобные единицы измерения (КБ, МБ и т.д.)
-- AS задаёт названия столбцов результата
SELECT
    pg_size_pretty(pg_table_size('tickets')) AS table_size,
    pg_size_pretty(pg_indexes_size('tickets')) AS indexes_size,
    pg_size_pretty(pg_total_relation_size('tickets')) AS total_size;


-- 14. Проверяем размеры отдельных индексов
-- expect: rows
-- pg_indexes — системное представление PostgreSQL со сведениями об индексах
-- indexname содержит название индекса, tablename — название его таблицы
-- ::regclass преобразует название индекса в идентификатор объекта базы
-- pg_relation_size возвращает размер основного файла хранения объекта в байтах
SELECT
    indexname,
    pg_size_pretty(pg_relation_size(indexname::regclass)) AS index_size
FROM pg_indexes
WHERE schemaname = 'public'
  AND tablename = 'tickets'
ORDER BY pg_relation_size(indexname::regclass) DESC;  -- DESC сортирует размеры от большего к меньшему