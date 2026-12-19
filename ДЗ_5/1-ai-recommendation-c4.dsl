workspace "M.Видимо - Recommendation System" {
    model {
        customer = person "Покупатель" "Клиент М.Видимо"

        bitrix = softwareSystem "Bitrix" "Сайт на Bitrix (источник поведенческих событий) - стриминг"
        1c = softwareSystem "1С" "Учётная система 1С (каталог, заказы, чеки, возвраты, остатки) - батч"

        recsys = softwareSystem "Recommendation System" "Интеллектуальная система рекомендаций" {
            identity = container "Identity Resolution" "Изолированная таблица маппинга(телефон -> user_key), телефон как ПДн не покидает этот слой" "Python/FastAPI"

            kafka = container "Kafka" "Буфер поведенческих событий" "Apache Kafka"

            stream = container "Stream Processor" "Очистка, дедупликация, фильтрация ботов, сессии, обновление онлайн-фич" "Spark Structured Streaming"

            batch = container "Batch Processor" "Расчёт оффлайн-фич, обучение модели, запуск генерации эмбеддингов, запуск материализации" "Spark / Python"

            lakehouse = container "Lakehouse" "Источник истины (Raw / Clean / Offline Store фич / каталог / заказы / возвраты)" "MinIO + Apache Iceberg"

            embedding = container "Embedding Model" "Локальная модель для генерации векторов товаров" "SBERT"

            vectorDb = container "Vector DB" "Поиск эмбеддингов товаров" "Qdrant"

            onlineStore = container "Online Store" "Онлайн-фичи и кэш состояния (купленное, наличие, возвраты)" "Redis"

            featureStore = container "Feature Store" "Контракт: определения и версии фич + движок материализации Offline -> Lakehouse, Online -> Online Store" "Feast"

            modelRegistry = container "Model Registry" "Версии моделей, привязка к версиям фич, метрики" "MLflow"

            api = container "Recommendation API" "Serving: читает Online Store, Vector DB и определения фич, возвращает рекомендации" "FastAPI"
        }

        customer -> bitrix "Использует сайт/приложение"
        customer -> recsys "Видит блок рекомендаций"

        bitrix -> identity "Поведенческие события (телефон)" "HTTP/JSON"
        1c -> identity "Заказы, возвраты (телефон)" "Batch"
        1c -> lakehouse "Каталог (батч, напрямую)" "Batch"

        identity -> kafka "События Bitrix с user_key (стриминг)" "Kafka Producer"
        identity -> lakehouse "Данные 1С с user_key (батч)" "Batch"

        kafka -> stream "Потребляет поток" "Kafka Consumer"
        stream -> lakehouse "Очищенные события (Raw / Clean)" "Batch write"
        stream -> onlineStore "Онлайн-фичи (по определениям Feature Store)" "Write"

        lakehouse -> batch "Читает для оффлайн-фич, обучения, материализации" "Spark"
        batch -> lakehouse "Пишет оффлайн-фичи, обучающие выборки" "Spark"
        batch -> embedding "Каталог для эмбеддингов" "Batch"
        batch -> modelRegistry "Модели и версии" "API"
        batch -> featureStore "Запуск материализации оффлай-фич" "API"

        embedding -> vectorDb "Векторы товаров" "Write"

        featureStore -> lakehouse "Offline Store (контракт)" "Offline"
        featureStore -> onlineStore "Публикация последних значений оффлай-фич" "Write"

        api -> onlineStore "Online-фичи, состояние для фильтров" "Read"
        api -> vectorDb "Поиск кандидатов" "API"
        api -> featureStore "Определения фич" "SDK"

        bitrix -> api "Запрос рекомендаций" "HTTP/REST"
        api -> bitrix "Список рекомендаций (item_id, score)" "HTTP/JSON"
    }

    views {
        systemContext recsys "SystemContext" {
            include *
            autolayout lr
            description "Recommendation System в контексте источников и потребителей"
        }

        container recsys "Containers" {
            include *
            autolayout lr
            description "Контейнеры Recommendation System: поток данных от источников до serving"
        }

        styles {
            element "Person" {
                shape person
                background #08427b
                color #ffffff
            }
            element "Software System" {
                background #1168bd
                color #ffffff
            }
            element "Container" {
                background #438dd5
                color #ffffff
            }
        }
    }
}