# Tiny Thieves

Ты — вор размером с мышь. Вместе с другими игроками крадёшь всё ценное из спальни спящего великана.
Шумишь — великан просыпается и охотится на самого громкого. Спасает только мышиная нора.

Дизайн-документ: [docs/GDD.md](docs/GDD.md). Правила для агентов: [AGENTS.md](AGENTS.md).

## Запуск на Windows (один раз)

1. Установи Rokit: скачай `rokit-*-windows-x86_64.zip` из релизов
   https://github.com/rojo-rbx/rokit/releases, распакуй и запусти `rokit.exe self-install`.
   Перезапусти терминал.
2. В папке проекта:
   ```powershell
   rokit install
   rojo plugin install
   ```
3. Собери плейс и открой его в Studio:
   ```powershell
   rojo build -o TinyThieves.rbxl
   start TinyThieves.rbxl
   ```
4. Для живой синхронизации: `rojo serve`, затем в Studio вкладка Plugins → Rojo → Connect.
   Правки в `src/` сразу появляются в Studio.
5. Чтобы сохранялся прогресс в тестах: Game Settings → Security →
   Enable Studio Access to API Services (нужно один раз опубликовать плейс).

Без карты игра сама строит серую тестовую спальню (`MapBootstrap`), так что можно сразу жать Play.

## Подключить Claude Code и Codex к Studio

1. Studio: Assistant → Settings → MCP Servers → Quick connect, включи Claude Code и Codex CLI.
2. Открой эту папку в Claude Code (`claude`) или Codex (`codex`).
   Claude читает `CLAUDE.md`, Codex — `AGENTS.md`, правила одни и те же.
3. Полезные скиллы (по желанию): `npx skills add TabooHarmony/roblox-brain`.

Пример первой задачи для агента:

> Прочитай AGENTS.md. Запусти плейтест через Studio MCP и проверь чек-лист из AGENTS.md.
> Найди и почини ошибки в Output.

## Управление

- WASD — бег (громко)
- C / Left Ctrl / кнопка Sneak — красться (тихо, медленно)
- E (зажать) — украсть предмет
- Кнопка Shop — улучшения

## Что уже есть (MVP v0.1)

- Шумометр: бег, прыжки и падения с высоты будят великана, красться почти бесшумно
- Великан: спит → ворочается → встаёт → гонится за самым шумным → возвращается в кровать
- Лут 6 видов, ценнее — выше на мебели и рядом с кроватью
- Нора: безопасная зона и продажа лута
- Магазин: сумка, тихие ботинки, скорость
- Сохранение прогресса, заготовка под геймпасс 2x Cash и продажу валюты
- HUD, уведомления, красная виньетка и тряска камеры во время погони
