# herdr-win — ручная интеграция pi ↔ herdr для Windows

Активная интеграция редактора [pi](https://github.com/earendil-works/pi) с терминальным мультиплексором [herdr](https://herdr.dev) (agent multiplexer), адаптированная под Windows.

## Зачем это нужно

На macOS / Linux интеграция ставится одной командой:

```bash
herdr integration install pi
```

Она копирует `herdr-agent-state.ts` в `~/.pi/agent/extensions/`, и при запуске pi через herdr интеграция сразу работает.

На Windows эта команда **явно запрещена** в исходниках herdr — в `src/integration/registry.rs:60-69` whitelistent поддерживаемых таргетов на Windows содержит только:

```rust
Claude | Codex | Copilot | Droid | Kimi | Qodercli
```

`Pi` в этот список не входит, поэтому `herdr integration install pi` возвращает:

```
pi integration is not supported on Windows
```

При этом сам herdr-сервер на Windows:
- ✅ корректно стартует `pi` в pane
- ✅ выставляет переменные окружения `HERDR_ENV`, `HERDR_PANE_ID`, `HERDR_SOCKET_PATH`, `HERDR_TAB_ID`, `HERDR_WORKSPACE_ID` в дочерний процесс
- ❌ не умеет положить `herdr-agent-state.ts` в папку расширений pi

Этот пакет закрывает дыру: та же TypeScript-расширение, которое herdr ставит на других ОС, упаковано сюда и ставится вручную.

## Что внутри

```
herdr-win/
├── README.md                ← этот файл
├── herdr-agent-state.ts     ← TypeScript-расширение (verbatim из herdr src/integration/assets/pi/)
├── install.ps1              ← установщик для Windows PowerShell
├── uninstall.ps1            ← деинсталлятор
└── LICENSE                  ← AGPL-3.0-or-later (наследуется от herdr)
```

`herdr-agent-state.ts` — это официальный скрипт herdr (`HERDR_INTEGRATION_VERSION=5`), не модифицированный. Подробности устройства — ниже.

## Установка

### Вариант 1 — автоматически (рекомендуется)

Из PowerShell:

```powershell
.\install.ps1
```

Скрипт:
1. Создаёт `%USERPROFILE%\.pi\agent\extensions\`, если её нет
2. Копирует `herdr-agent-state.ts` туда
3. Проверяет, что `herdr.exe` доступен в PATH
4. Проверяет, что наш `pi.cmd` есть в PATH

### Вариант 2 — вручную

```powershell
New-Item -ItemType Directory -Force -Path "$env:USERPROFILE\.pi\agent\extensions"
Copy-Item .\herdr-agent-state.ts "$env:USERPROFILE\.pi\agent\extensions\herdr-agent-state.ts"
```

### Удаление

```powershell
.\uninstall.ps1
```

или

```powershell
Remove-Item "$env:USERPROFILE\.pi\agent\extensions\herdr-agent-state.ts"
```

После установки перезапустите pi, чтобы расширение подхватилось (в TUI: `/reload`).

## Использование

**Главное правило:** для активации интеграции pi должен быть запущен **через herdr**, а не напрямую в шелле. Иначе herdr не выставит нужные env-переменные, и расширение молча отключится (см. `enabled()` в `herdr-agent-state.ts`).

Запускать можно так:

```powershell
# В текущей рабочей директории, в новом pane текущего workspace
herdr agent start pi -- pi.cmd

# Сплит справа
herdr agent start pi -- pi.cmd --split right

# В новой вкладке конкретного workspace, с указанным cwd
herdr agent start pi -- pi.cmd --cwd C:\Users\you\Projects\my-app
```

Почему именно `pi.cmd`, а не просто `pi`: на Windows herdr запускает процесс через `CreateProcessW`, и bare-имя `pi` указывает на bash-script с shebang (`#!/bin/sh`), который Windows не может исполнить как PE. `pi.cmd` из поставки `pi-node` — это правильный Windows-launcher, который herdr корректно подхватывает.

Если всё сделано правильно, в выводе pi при старте появится строка:

```
[Extensions]
  herdr-agent-state.ts
```

### Проверка, что интеграция активна

```powershell
herdr agent list
```

В ответе у запущенного через herdr pane будет `name: "pi"`, и при работе LLM `agent_status` будет переключаться `idle → working → idle` в реальном времени (а не только по строке `Working...` в терминале).

Для детальной диагностики:

```powershell
herdr agent explain w1:p1
```

`fallback_reason` должен быть `None` пока pi работает, и `default_known_agent_idle_fallback` в простое. Если всегда `default_known_agent_idle_fallback` — расширение не активировано (чаще всего из-за того, что pi запущен не через herdr).

## Как это работает

herdr запускает каждый pane в pty, выставляя переменные:

| Переменная | Пример значения | Назначение |
|---|---|---|
| `HERDR_ENV` | `1` | Главный флаг активации. Расширение pi читает его и активируется только если `=== "1"` |
| `HERDR_SOCKET_PATH` | `C:\Users\you\AppData\Roaming\herdr\herdr.sock` | Путь к Unix-сокету herdr-сервера (на Windows — `AFD`-сокет по этому пути) |
| `HERDR_PANE_ID` | `w1:p3` | Идентификатор pane в формате `<workspace>:<pane>` |
| `HERDR_TAB_ID` | `w1:t1` | Идентификатор таба |
| `HERDR_WORKSPACE_ID` | `w1` | Идентификатор workspace |

`herdr-agent-state.ts` — стандартное pi-расширение. Оно подписывается на события жизненного цикла pi:

- `session_start` → отправляет `pane.report_agent_session` (регистрирует pi-сессию на стороне herdr)
- `agent_start` → отправляет `pane.report_agent` со `state: "working"`
- `agent_end` → после debounce 250 мс шлёт `state: "idle"` (или `"blocked"` при retryable-ошибке провайдера)
- `session_shutdown` (reason: `quit`) → `pane.release_agent` — herdr отпускает pane-управление

Транспорт — обычный TCP/AFD connect к `HERDR_SOCKET_PATH`, JSON-строки через `\n`. Расширение ставит таймауты 500 мс / 1500 мс (один retry) и гоняет очередь, чтобы не терять события при медленном herdr-сервере.

## Обновление

Свежая версия `herdr-agent-state.ts` всегда лежит в исходниках herdr:

```
https://github.com/ogulcancelik/herdr/blob/master/src/integration/assets/pi/herdr-agent-state.ts
```

Чтобы обновить — просто скопировать свежий файл поверх:

```powershell
# из папки herdr-win
Copy-Item .\herdr-agent-state.ts "$env:USERPROFILE\.pi\agent\extensions\herdr-agent-state.ts" -Force
```

После — `/reload` в pi.

Версия скрипта указана в его первых строках:

```ts
// HERDR_INTEGRATION_VERSION=5
```

## Известные ограничения

- herdr-agent-state.ts не отслеживает состояние `working`, пока pi не дёрнул LLM — `enabled()` смотрит только на env-vars, не на сам факт, что pi в pane. Поэтому для активации **обязательно** запускать pi через herdr.
- На текущей версии herdr (0.7.x) Windows-сборка не умеет `herdr integration install pi`. Если в будущих версиях это починят, этот пакет можно будет удалить — `herdr integration install pi` сделает то же самое.
- `pi.cmd` — Windows-обёртка из поставки `pi-node`. Если в вашей установке его нет (например, вы поставили pi через npm глобально без `pi-node`), замените команду запуска на `npx pi` или эквивалент.

## Лицензия

`herdr-agent-state.ts` взят из исходников herdr и распространяется под **AGPL-3.0-or-later** (см. `LICENSE`). Сам herdr — dual-licensed (AGPL-3.0 или commercial), подробнее: <https://herdr.dev>.

Весь остальной контент этого репозитория (скрипты `install.ps1` / `uninstall.ps1`, `README.md`) — MIT, делайте что хотите.
