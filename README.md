# PVOGame

## О проекте

* Мобильная игра жанра Tower Defense про ПВО на iOS (SpriteKit и GameplayKit).
* В основе геймплея, обучения и экономики лежат дизайн-принципы Plants vs. Zombies.
* Правила проектирования уровней, волн и экономики находятся в `.agents/skills/design-levels/SKILL.md`.
* Контракт дизайна интерфейса находится в `DESIGN.md`, а внешний UI-скилл `impeccable` подключён через `.agents/skills.json` и git submodule `.agents/vendor/impeccable`.
* Инструкция по генерации и валидации идей дизайна находится в `.agents/skills/design-ideas/SKILL.md`.
* Инструкция по тестированию дизайна и визуальной проверке находится в `.agents/skills/test-design/SKILL.md`.

## Локальная работа с репозиторием

* Клонирование с подмодулями (скиллами): `git clone --recurse-submodules https://github.com/FrizerPRO/PVOGame.git`
* Если репозиторий уже склонирован без подмодулей, инициализируй их: `git submodule update --init`
* Обновление внешнего UI-скилла `impeccable` до последней версии: `git submodule update --remote`
* Запуск unit-тестов на симуляторе iOS: `xcodebuild test -project PVOGame.xcodeproj -scheme PVOGame -destination 'platform=iOS Simulator,name=iPhone 18 Pro' -only-testing:PVOGameTests`
