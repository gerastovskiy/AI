workspace "AI Recommendation System" "AI-система персонализированных рекомендаций ритейлера М.Видимо" {

    model {
        # --- Акторы ---
        customer = person "Клиент" "Пользователь сайта" {
            tags "External User"
        }

        annotator = person "Аннотатор" "Размечает данные для оценки качества рекомендаций и валидирует ответы" {
            tags "Internal User"
        }

        dataScientist = person "Data Scientist" "Анализирует метрики качества и распределение векторов в Vector DB" {
            tags "Internal User"
        }

        # --- Внешние системы ---
        bitrix = softwareSystem "Bitrix" "Сайт на Bitrix (единая точка входа)" {
            tags "External System"
        }

        1C = softwareSystem "1C" "Учётная система 1C (заказы, чеки, остатки)" {
            tags "External System"
        }

        llmProvider = softwareSystem "LLM Provider" "Внешний API генерации текста (Т1GPT, YandexGPT и т.п.), эмбеддинги — локальные" {
            tags "External System"
        }

        # --- Наша система ---
        aiSystem = softwareSystem "AI Recommendation System" "Рекомендательная система" {
            tags "Target System"

            apiGateway = container "API Gateway" "Единая точка входа в AI-систему (server-to-server)" "Nginx"

            aiService = container "AI Service" "Оркестрация рекомендаций: retrieval, ranking (внутри оркестратора), вызов LLM, сборка ответа" "Java / Spring Boot" {

                recommendationController = component "Recommendation Controller" "Принимает запросы на рекомендации от API Gateway, валидирует, передаёт в оркестратор" "Spring RestController"

                annotationController = component "Annotation Controller" "Принимает разметку от API Gateway" "Spring RestController"

                recommendationOrchestrator = component "Recommendation Orchestrator (RAG Manager)" "Единый пайплайн: retrieval → промпт → LLM → сборка ответа" "Spring Service"

                localEmbeddingModel = component "Local Embedding Model" "Генерирует вектор запроса локально (та же модель, что в ETL Worker)" "Spring AI TransformersEmbeddingModel"

                vectorSearchClient = component "Vector Search Client" "Семантический поиск кандидатов: текст → вектор → поиск в векторной БД" "Spring AI VectorStore"

                sqlRepository = component "SQL Repository" "Чтение метаданных, запись логов и разметки" "Spring Data JPA"

                llmClient = component "LLM Client" "Вызов LLM Gateway и парсинг ответа" "Spring AI ChatClient"
            }

            llmGateway = container "LLM Gateway" "Контроль исходящего трафика во внешние LLM: фильтрация, выбор модели, retry, учёт токенов" "Python"

            etlWorker = container "ETL Worker" "Выгрузка SKU/заказов из 1C, локальная генерация эмбеддингов (та же модель, что в AI Service), обновление индекса" "Python [Requires GPU]"

            vectorDb = container "Vector DB" "Хранение эмбеддингов и семантический поиск" "Qdrant / Milvus [High RAM]" {
                tags "Database"
            }

            sqlDb = container "SQL DB" "Метаданные рекомендаций, логи, разметка, конфигурации" "PostgreSQL" {
                tags "Database"
            }

            monitoring = container "Monitoring & Logging" "Сбор метрик качества рекомендаций, трейсов LLM, логов ошибок" "Prometheus + Grafana + OpenTelemetry"
        }

        # --- Связи уровня контейнеров (C2) ---
        customer -> bitrix "Просматривает витрину, видит блок рекомендаций" "HTTPS"
        bitrix -> apiGateway "Запрос рекомендаций (server-to-server)" "HTTPS/JSON (mTLS)"
        apiGateway -> aiService "Маршрутизация запроса" "Internal HTTP"
        aiService -> vectorDb "Семантический поиск похожих SKU" "gRPC"
        aiService -> sqlDb "Чтение метаданных, запись логов" "SQL"
        aiService -> llmGateway "Генерация объяснений / ранжирование" "Internal HTTP"
        llmGateway -> llmProvider "Вызов модели" "External API"

        etlWorker -> 1C "Выгрузка заказов/чеков/SKU" "REST API"
		etlWorker -> vectorDb "Обновление индекса" "gRPC"
        etlWorker -> sqlDb "Запись метаданных ETL-прогонов" "SQL"

        annotator -> bitrix "Экспертный режим разметки" "HTTPS"
        bitrix -> apiGateway "Сохранение разметки (server-to-server)" "HTTPS/JSON (mTLS)"
        apiGateway -> aiService "Сохранение разметки" "Internal HTTP"
        aiService -> sqlDb "Запись разметки" "SQL"

        dataScientist -> vectorDb "Анализ распределения векторов" "HTTP/JSON"

        aiService -> monitoring "Отправка метрик и трейсов" "OTLP"
        llmGateway -> monitoring "Трейсы LLM и токены" "OTLP"
        etlWorker -> monitoring "Метрики ETL-прогонов" "OTLP"
        dataScientist -> monitoring "Просмотр дашбордов качества" "HTTPS"

        # --- Связи уровня компонентов (C3) ---
        apiGateway -> recommendationController "Запрос рекомендаций" "Internal HTTP"
        apiGateway -> annotationController "Сохранение разметки" "Internal HTTP"

        recommendationController -> recommendationOrchestrator "Передаёт запрос"
        annotationController -> sqlRepository "Сохраняет разметку"

        recommendationOrchestrator -> vectorSearchClient "1. Кандидаты"
        recommendationOrchestrator -> sqlRepository "2. Контекст и метаданные"
        recommendationOrchestrator -> llmClient "3. Промпт → ответ"
        recommendationOrchestrator -> monitoring "Метрики пайплайна" "OTLP"

        vectorSearchClient -> localEmbeddingModel "Вектор запроса" "in-process"
        vectorSearchClient -> vectorDb "gRPC"
        sqlRepository -> sqlDb "SQL"
        llmClient -> llmGateway "Internal HTTP"
    }

    views {
        container aiSystem "ContainerDiagram" {
            include *
            include element.type==Person
            autoLayout lr
            title "C4 Level 2: Containers — AI Recommendation System"
            description "Bitrix — единая точка входа; API Gateway — граница AI-системы; AI Service (Spring Boot, локальные эмбеддинги), LLM Gateway, ETL Worker, Vector DB, SQL DB, Monitoring"
        }

        component aiService "ComponentDiagram" {
            include *
            autoLayout lr
            title "C4 Level 3: Components — AI Service (Java / Spring Boot)"
            description "Внутренняя структура AI Service: контроллеры рекомендаций и разметки, оркестратор (RAG Manager), локальная embedding-модель, Spring AI VectorStore и ChatClient, JPA-репозиторий"
        }

        styles {
            element "Internal User" {
                shape Person
                background #08427b
                color #ffffff
            }
            element "External User" {
                shape Person
                background #08427b
                color #ffffff
            }
            element "External System" {
                background #999999
                color #ffffff
            }
            element "Database" {
                shape Cylinder
            }
            element "Target System" {
                background #1168bd
                color #ffffff
            }
            element "Component" {
                background #85bbf0
                color #000000
                shape Component
            }
        }
    }
}