<div align="center">

<a id="english-version"></a>

# VTabs.el

**VS Code-style buffer tabs for GNU Emacs — fast, pure-vector, and zero external dependencies.**

![GNU Emacs](https://img.shields.io/badge/GNU%20Emacs-29.1%2B-7F5AB6?style=for-the-badge&logo=gnuemacs&logoColor=white)
![Zero Dependencies](https://img.shields.io/badge/Dependencies-0-a6e3a1?style=for-the-badge)
![Cairo SVG](https://img.shields.io/badge/Icons-Cairo%20SVG-89b4fa?style=for-the-badge)
![12 Shapes & Themes](https://img.shields.io/badge/12%20Shapes%20%C2%B7%2012%20Themes-cba6f7?style=for-the-badge)

[![Читать на русском](https://img.shields.io/badge/%F0%9F%87%B7%F0%9F%87%BA_%D0%A7%D0%B8%D1%82%D0%B0%D1%82%D1%8C_%D0%BD%D0%B0_%D1%80%D1%83%D1%81%D1%81%D0%BA%D0%BE%D0%BC_%E2%86%93-1e1e2e?style=for-the-badge&labelColor=313244)](#russian-version)

<br>

![VTabs.el preview](assets/hero.png)

</div>

---

## Why VTabs.el?

If you're used to **VS Code** tabs, Emacs's built-in `tab-line` feels pretty barebones out of the box, while `centaur-tabs` takes over `header-line` (clashing with LSP/Eglot breadcrumbs, `Info`, and `Magit`), requires `nerd-icons` + patched fonts, and mixes buffers across split windows.

**VTabs.el** takes a cleaner approach:

- **Built on native `tab-line`** — leaves `header-line` completely free for breadcrumbs and other modes.
- **Zero dependencies & no Nerd Fonts required** — file icons, tab shapes, close buttons, and indicators are rendered on the fly via Emacs's built-in Cairo SVG engine (with a clean text fallback in `emacs -nw`).
- **True per-window tabs** — every split (`C-x 3` / `C-x 2`) keeps its own independent, stable tab list, just like VS Code *Editor Groups*.
- **Real buffer closing** — clicking `×` (or middle-clicking a tab) calls `kill-buffer` (prompting to save unsaved changes) instead of silently burying the buffer.
- **Unsaved indicator dot `●`** — replaces `×` whenever a file has unsaved edits.
- **Smart disambiguation** — shows `index.ts · api` and `index.ts · ui` instead of `index.ts<2>`.

---

## 12 Tab Shapes & 4 Accent Positions

Tired of plain rectangles? Switch between **12 vector tab shapes** (`bar`, `rounded`, `chrome`, `slant`, `slant-left`, `slant-right`, `chamfer`, `wave`, `arrow`, `chevron`, `step`, `zigzag`) and **4 accent bar positions** (`left`, `under`, `over`, `none`).

<div align="center">

![VTabs.el 12 tab shapes](assets/shapes.png)

</div>

---

## 12 Built-in Color Themes

From **Catppuccin Mocha** with multiple accents to **Tokyo Night**, **Dracula**, **Nord**, **Gruvbox Dark**, **Rosé Pine**, and **Cyberpunk Neon**:

<div align="center">

![VTabs.el 12 color themes](assets/themes.png)

</div>

---

## Built-in SVG Icons for Languages & Configs

No need to install icon packs or patched fonts. `VTabs.el` ships crisp vector icons for **programming languages** (Rust, Python, TypeScript, JS, React, Go, C/C++/C#, Java, Kotlin, Swift, Lua, Nix, Haskell, Emacs Lisp, Ruby, PHP, Zig, Shell, SQL, GraphQL), **markup & styles** (HTML, CSS, SCSS, Vue, Svelte, Markdown, Org, LaTeX, XML, SVG), **configs & tooling** (JSON, YAML, TOML, Dockerfile, Git, Makefile, `.env`, diff, images), and **Gnus** mail buffers.

<div align="center">

![VTabs.el built-in SVG icons](assets/icons.png)

</div>

---

## Live Preview Right in the Minibuffer

Every visual option can be previewed live without touching your config file (works with Vertico or standard completion): as you move up and down the list, **tabs update in real time**.

- Press `RET` — confirms and saves the choice to `custom.el`.
- Press `C-g` — cancels and instantly reverts everything back to how it was, leaving no trace on disk.

Live preview works for tab shapes, color themes, accent bar position, tab height (`18–48 px`), max label width, and even when adding or excluding `*...*` buffers.

---

## Quick Install

Drop `VTabs.el` into any directory on your `load-path` (e.g. `~/.config/emacs/lisp/VTabs.el`) and add this to `init.el`:

```elisp
(add-to-list 'load-path (locate-user-emacs-file "lisp"))
(require 'VTabs)
(vtabs-mode 1)
```

Or with `use-package`:

```elisp
(use-package VTabs
  :load-path "lisp"
  :config
  (vtabs-mode 1))
```

> [!TIP]
> If you also use `tab-bar-mode` at the top as a custom toolbar and want `VTabs.el` to sit completely flush against it with 0px gap, set `(internal-border-width . 0)` in `early-init.el` (and keep text padding via `left-fringe` / `right-fringe`).

---

## Controls & Commands

### Mouse & Keyboard

| Action | Effect |
| --- | --- |
| `Left-click` tab | Switch to buffer |
| `Left-click` `×` / `●` or `Middle-click` tab | Kill buffer (`kill-buffer`) |
| `Drag` tab with `Left-click` | Reorder tabs inside the window |
| `Scroll wheel` over tab bar | Scroll tabs horizontally |
| `Right-click` tab | Context menu (close others/right/saved, split right, hide buffer, settings) |
| `C-<tab>` / `C-S-<tab>` | Next / previous tab in current window |

### Interactive Commands (`M-x`)

| Command | Description |
| --- | --- |
| `M-x vtabs-settings` | All-in-one settings hub (shape, theme, bar, height, icons, buffers) |
| `M-x vtabs-set-style` | Pick a tab shape with live preview (`C-g` to cancel) |
| `M-x vtabs-set-theme` | Pick a color theme with live preview (`C-g` to cancel) |
| `M-x vtabs-set-bar-style` | Pick accent bar position (`left`, `under`, `over`, `none`) |
| `M-x vtabs-set-height` / `vtabs-set-max-label-width` | Adjust tab height (px) and max label width |
| `M-x vtabs-cycle-style` / `vtabs-cycle-theme` | Cycle through shapes or themes |
| `M-x vtabs-manage-special-buffers` | Manage `*...*` buffers (`*scratch*`, Gnus, custom exclusions) |
| `M-x vtabs-reset-settings` | Reset visual settings back to defaults |

---

## Managing `*...*` Buffers (`*scratch*`, Gnus & Exclusions)

By default, noisy buffers like `*Messages*`, `*Completions*`, and ` *corfu*` stay hidden while `*scratch*` is visible. You can customize this on the fly:

- **One click from the right-click menu**: *"Скрыть этот буфер из вкладок"* or the **Буферы в звёздочках** submenu.
- **Gnus preset**: `M-x vtabs-toggle-gnus-buffers` shows `*Group*`, `*Summary*`, `*Article*`, `*Server*`, and `message-mode` with a mail icon.
- **Include / exclude rules**: `M-x vtabs-include-buffer` and `M-x vtabs-exclude-buffer` accept exact names (`*scratch*`, `*eshell*`) or regexps prefixed with `re:` (e.g. `re:\*Summary`).

Or configure them in `init.el`:

```elisp
;; Hide *Messages*, always show Gnus & *vterm*
(setq vtabs-excluded-special-buffers '("*Messages*")
      vtabs-included-special-buffers '("*Mocha*" "*scratch*" "*vterm*")
      vtabs-included-modes '(gnus-group-mode gnus-summary-mode gnus-article-mode))

;; Custom icon override by filename regexp or major-mode
(setq vtabs-custom-icon-alist
      '(("\\.env\\.prod\\'" . (config . "#f38ba8"))
        (my-custom-mode   . (elisp . "#a6e3a1"))))
```

---

<div align="center">

<a id="russian-version"></a>

## Русская версия

[![Back to English](https://img.shields.io/badge/%F0%9F%87%AC%F0%9F%87%A7_Back_to_English_%E2%86%91-1e1e2e?style=for-the-badge&labelColor=313244)](#english-version)

</div>

### Зачем VTabs.el?

Если вы привыкли к вкладкам в **VS Code**, встроенный `tab-line` в Emacs из коробки слишком простой, а `centaur-tabs` забирает себе `header-line` (конфликтуя с хлебными крошками LSP/Eglot, `Info` и `Magit`), требует `nerd-icons` со шрифтами и смешивает буферы разных окон.

**VTabs.el** работает иначе:

- **Поверх нативного `tab-line`** — `header-line` остаётся полностью свободным.
- **Ноль зависимостей и шрифтов** — все иконки, формы вкладок, крестики и индикаторы рисуются через встроенный Cairo SVG (а в терминале `emacs -nw` аккуратно заменяются на текст).
- **Настоящие пооконные вкладки** — у каждого сплита (`C-x 3` / `C-x 2`) свой независимый список вкладок.
- **Реальное закрытие по крестику** — клик по `×` (или СКМ по вкладке) вызывает `kill-buffer` (с запросом сохранения), а не прячет буфер в фон.
- **Точка `●` для несохранённых файлов** и **умные имена** (`index.ts · api` и `index.ts · ui` вместо `index.ts<2>`).
- **12 форм вкладок, 4 позиции полоски, 12 цветовых тем и живой предпросмотр** прямо в минибуфере (листаешь стрелками — вкладки меняются сразу, `RET` сохраняет в `custom.el`, `C-g` откатывает назад без записи).

### Быстрая установка

Положите `VTabs.el` в директорию из `load-path` (например, `~/.config/emacs/lisp/VTabs.el`) и добавьте в `init.el`:

```elisp
(add-to-list 'load-path (locate-user-emacs-file "lisp"))
(require 'VTabs)
(vtabs-mode 1)
```

> [!TIP]
> Если сверху используется `tab-bar-mode` как тулбар и нужно, чтобы вкладки прилегали к нему вплотную без зазора, задайте `(internal-border-width . 0)` в `early-init.el` (оставив отступы текста через `left-fringe` / `right-fringe`).

### Основные команды (`M-x`)

| Команда | Что делает |
| --- | --- |
| `M-x vtabs-settings` | Единое меню всех настроек |
| `M-x vtabs-set-style` | Выбрать форму из 12 вариантов с предпросмотром (`C-g` — отмена) |
| `M-x vtabs-set-theme` | Выбрать тему из 12 палитр с предпросмотром (`C-g` — отмена) |
| `M-x vtabs-set-bar-style` | Позиция акцентной полоски (`left`, `under`, `over`, `none`) |
| `M-x vtabs-set-height` / `vtabs-set-max-label-width` | Высота в пикселях и ширина подписей (с предпросмотром) |
| `M-x vtabs-manage-special-buffers` | Настроить `*scratch*`, Gnus (`*Group*`, `*Summary*`) и исключения |
| `M-x vtabs-toggle-gnus-buffers` | В один клик показать или скрыть вкладки Gnus |
| `M-x vtabs-reset-settings` | Сбросить визуальные настройки к значениям по умолчанию |

Переключение вкладок с клавиатуры: `C-<tab>` / `C-S-<tab>`. По **ПКМ** на любой вкладке открывается полное контекстное меню с быстрым скрытием буфера и настройками.

---

<div align="center">
<sub>Made for a cozy Emacs · Pull Requests &amp; Issues welcome</sub>
</div>
