;;; VTabs.el --- VS Code style buffer tabs for Emacs -*- lexical-binding: t; -*-

;; Author: Polym
;; Version: 1.0.0
;; Package-Requires: ((emacs "29.1"))
;; Keywords: convenience, frames, tabs

;;; Commentary:

;; Window-local VS Code style buffer tabs built on top of `tab-line'
;; and styled for Catppuccin Mocha, with Cairo SVG file icons,
;; modified indicator dot, real `kill-buffer' close buttons,
;; customizable special buffer filtering, and Ctrl+Tab navigation.

;;; Code:

(require 'cl-lib)
(require 'seq)
(require 'subr-x)
(require 'tab-line)

(defgroup vtabs nil
  "VS Code style buffer tabs for Emacs."
  :group 'convenience
  :prefix "vtabs-")

(defvar vtabs-mode nil)
(defvar vtabs--svg-cache (make-hash-table :test #'equal)
  "Cache for generated SVG image descriptors.")

(defun vtabs--force-update (&optional all)
  "Force `tab-line' redisplay across windows (Emacs 29+ safe)."
  (if (fboundp 'tab-line-force-update)
      (tab-line-force-update all)
    (force-mode-line-update all)))

(defun vtabs--track-tap (event)
  "Track touchscreen tap EVENT when `tab-line-track-tap' is available."
  (if (fboundp 'tab-line-track-tap)
      (tab-line-track-tap event)
    t))

(defun vtabs--event-start (event)
  "Return start position of EVENT (Emacs 29+ safe)."
  (if (fboundp 'tab-line-event-start)
      (tab-line-event-start event)
    (event-start event)))

(defun vtabs--set-and-refresh (sym val)
  "Set custom variable SYM to VAL and refresh tab-line if active."
  (set-default sym val)
  (when vtabs-mode
    (clrhash vtabs--svg-cache)
    (vtabs--apply-settings)
    (vtabs--force-update t)))

(defcustom vtabs-style 'bar
  "Форма вкладок (12 вариантов Cairo SVG)."
  :type '(choice (const :tag "Классическая (bar)" bar)
                 (const :tag "Скруглённая (rounded)" rounded)
                 (const :tag "Браузерная (chrome)" chrome)
                 (const :tag "Скошенная трапеция (slant)" slant)
                 (const :tag "Скос слева (slant-left)" slant-left)
                 (const :tag "Ярлык папки (slant-right)" slant-right)
                 (const :tag "Срезанные углы (chamfer)" chamfer)
                 (const :tag "Волна (wave)" wave)
                 (const :tag "Стрелка Powerline (arrow)" arrow)
                 (const :tag "Шестиугольник (chevron)" chevron)
                 (const :tag "Ступеньки (step)" step)
                 (const :tag "Зигзаг (zigzag)" zigzag))
  :set #'vtabs--set-and-refresh
  :group 'vtabs)

(defcustom vtabs-theme 'catppuccin-mocha
  "Цветовая тема панели вкладок."
  :type '(choice (const :tag "Catppuccin Mocha (фиолетовый)" catppuccin-mocha)
                 (const :tag "Catppuccin Sapphire (голубой)" catppuccin-sapphire)
                 (const :tag "Catppuccin Rose (розовый)" catppuccin-rose)
                 (const :tag "Catppuccin Mint (мятный)" catppuccin-mint)
                 (const :tag "Catppuccin Peach (персиковый)" catppuccin-peach)
                 (const :tag "Catppuccin Macchiato" catppuccin-macchiato)
                 (const :tag "Tokyo Night" tokyo-night)
                 (const :tag "Dracula" dracula)
                 (const :tag "Nord" nord)
                 (const :tag "Gruvbox Dark" gruvbox-dark)
                 (const :tag "Rosé Pine" rose-pine)
                 (const :tag "Cyberpunk Neon" cyberpunk-neon))
  :set #'vtabs--set-and-refresh
  :group 'vtabs)

(defcustom vtabs-bar-style 'left
  "Расположение акцентной полоски активной вкладки."
  :type '(choice (const :tag "Слева (left)" left)
                 (const :tag "Снизу (under)" under)
                 (const :tag "Сверху (over)" over)
                 (const :tag "Без полоски (none)" none))
  :set #'vtabs--set-and-refresh
  :group 'vtabs)

(defcustom vtabs-show-special-buffers nil
  "Если non-nil, показывать служебные буферы (*Messages*, *Help* и др.)."
  :type 'boolean
  :set #'vtabs--set-and-refresh
  :group 'vtabs)

(defcustom vtabs-included-special-buffers '("*Mocha*" "*scratch*")
  "Список буферов со звёздочками, которые всегда видны как обычные вкладки.
Элементы могут быть точным именем буфера или иметь префикс \"re:\" для regexp."
  :type '(repeat string)
  :set #'vtabs--set-and-refresh
  :group 'vtabs)

(defcustom vtabs-excluded-special-buffers nil
  "Список конкретных буферов, которые всегда скрыты из вкладок.
Элементы могут быть точным именем буфера или иметь префикс \"re:\" для regexp.
Исключения имеют приоритет даже над `vtabs-show-special-buffers'."
  :type '(repeat string)
  :set #'vtabs--set-and-refresh
  :group 'vtabs)

(defcustom vtabs-included-modes nil
  "Список `major-mode', чьи буферы всегда отображаются во вкладках.
Например, режимы Gnus (`gnus-group-mode', `gnus-summary-mode')."
  :type '(repeat symbol)
  :set #'vtabs--set-and-refresh
  :group 'vtabs)

(defcustom vtabs-excluded-buffer-regexps
  '("\\` "
    "\\`\\*Echo Area"
    "\\`\\*Minibuf"
    "\\`\\*Completions\\*\\'"
    "\\`\\*Async-native-compile-log\\*\\'")
  "Регулярные выражения буферов, которые скрыты всегда."
  :type '(repeat regexp)
  :set #'vtabs--set-and-refresh
  :group 'vtabs)

(defcustom vtabs-excluded-modes
  '(completion-list-mode)
  "Список major-mode, в которых не показываются вкладки."
  :type '(repeat symbol)
  :set #'vtabs--set-and-refresh
  :group 'vtabs)

(defcustom vtabs-height 30
  "Высота панели вкладок в пикселях (GUI)."
  :type 'natnum
  :set #'vtabs--set-and-refresh
  :group 'vtabs)

(defcustom vtabs-max-label-width 28
  "Максимальная длина названия вкладки в символах."
  :type 'natnum
  :set #'vtabs--set-and-refresh
  :group 'vtabs)

(defcustom vtabs-show-icons t
  "Если non-nil, показывать цветные SVG-иконки типов файлов в GUI."
  :type 'boolean
  :set #'vtabs--set-and-refresh
  :group 'vtabs)

(defcustom vtabs-custom-icon-alist nil
  "Пользовательские переопределения иконок вкладок.
Список пар `(MATCH . (KIND . COLOR))', где MATCH — регулярное выражение
имени файла/буфера или символ `major-mode'."
  :type '(alist :key-type (choice regexp symbol)
                :value-type (cons symbol string))
  :set #'vtabs--set-and-refresh
  :group 'vtabs)

(defcustom vtabs-show-new-button t
  "Если non-nil, показывать кнопку «+» для открытия файла в конце вкладок."
  :type 'boolean
  :set #'vtabs--set-and-refresh
  :group 'vtabs)

(defcustom vtabs-fallback-buffer-function
  (lambda ()
    (if (fboundp 'mocha-home)
        (mocha-home)
      (get-buffer-create "*scratch*")))
  "Функция выбора буфера, если закрыта последняя видимая вкладка окна."
  :type '(choice function (const nil))
  :group 'vtabs)

;;;; Themes & Faces

(defconst vtabs--themes
  '((catppuccin-mocha
     :label "Catppuccin Mocha (фиолетовый)"
     :strip "#11111b" :active-bg "#1e1e2e" :active-fg "#cdd6f4" :active-dim-fg "#a6adc8"
     :inactive-bg "#181825" :inactive-fg "#9399b2" :hover-bg "#262637"
     :accent "#cba6f7" :accent-dim "#585b70"
     :close-fg "#a6adc8" :close-inactive-fg "#6c7086"
     :close-hover-bg "#45475a" :close-hover-fg "#f38ba8"
     :modified-fg "#f9e2af" :path-fg "#6c7086")
    (catppuccin-sapphire
     :label "Catppuccin Sapphire (голубой)"
     :strip "#11111b" :active-bg "#1e1e2e" :active-fg "#cdd6f4" :active-dim-fg "#a6adc8"
     :inactive-bg "#181825" :inactive-fg "#9399b2" :hover-bg "#262637"
     :accent "#74c7ec" :accent-dim "#585b70"
     :close-fg "#a6adc8" :close-inactive-fg "#6c7086"
     :close-hover-bg "#45475a" :close-hover-fg "#f38ba8"
     :modified-fg "#f9e2af" :path-fg "#6c7086")
    (catppuccin-rose
     :label "Catppuccin Rose (розовый)"
     :strip "#11111b" :active-bg "#1e1e2e" :active-fg "#cdd6f4" :active-dim-fg "#a6adc8"
     :inactive-bg "#181825" :inactive-fg "#9399b2" :hover-bg "#262637"
     :accent "#f5c2e7" :accent-dim "#585b70"
     :close-fg "#a6adc8" :close-inactive-fg "#6c7086"
     :close-hover-bg "#45475a" :close-hover-fg "#f38ba8"
     :modified-fg "#f9e2af" :path-fg "#6c7086")
    (catppuccin-mint
     :label "Catppuccin Mint (мятный)"
     :strip "#11111b" :active-bg "#1e1e2e" :active-fg "#cdd6f4" :active-dim-fg "#a6adc8"
     :inactive-bg "#181825" :inactive-fg "#9399b2" :hover-bg "#262637"
     :accent "#a6e3a1" :accent-dim "#585b70"
     :close-fg "#a6adc8" :close-inactive-fg "#6c7086"
     :close-hover-bg "#45475a" :close-hover-fg "#f38ba8"
     :modified-fg "#f9e2af" :path-fg "#6c7086")
    (catppuccin-peach
     :label "Catppuccin Peach (персиковый)"
     :strip "#11111b" :active-bg "#1e1e2e" :active-fg "#cdd6f4" :active-dim-fg "#a6adc8"
     :inactive-bg "#181825" :inactive-fg "#9399b2" :hover-bg "#262637"
     :accent "#fab387" :accent-dim "#585b70"
     :close-fg "#a6adc8" :close-inactive-fg "#6c7086"
     :close-hover-bg "#45475a" :close-hover-fg "#f38ba8"
     :modified-fg "#f9e2af" :path-fg "#6c7086")
    (catppuccin-macchiato
     :label "Catppuccin Macchiato"
     :strip "#181926" :active-bg "#24273a" :active-fg "#cad3f5" :active-dim-fg "#a5adcb"
     :inactive-bg "#1e2030" :inactive-fg "#939ab7" :hover-bg "#363a4f"
     :accent "#c6a0f6" :accent-dim "#5b6078"
     :close-fg "#a5adcb" :close-inactive-fg "#6e738d"
     :close-hover-bg "#494d64" :close-hover-fg "#ed8796"
     :modified-fg "#eed49f" :path-fg "#6e738d")
    (tokyo-night
     :label "Tokyo Night"
     :strip "#16161e" :active-bg "#1a1b26" :active-fg "#c0caf5" :active-dim-fg "#a9b1d6"
     :inactive-bg "#1f2335" :inactive-fg "#787c99" :hover-bg "#292e42"
     :accent "#7aa2f7" :accent-dim "#565f89"
     :close-fg "#a9b1d6" :close-inactive-fg "#565f89"
     :close-hover-bg "#3b4261" :close-hover-fg "#f7768e"
     :modified-fg "#e0af68" :path-fg "#565f89")
    (dracula
     :label "Dracula"
     :strip "#191a21" :active-bg "#282a36" :active-fg "#f8f8f2" :active-dim-fg "#bfbfbf"
     :inactive-bg "#21222c" :inactive-fg "#8b92a8" :hover-bg "#343746"
     :accent "#bd93f9" :accent-dim "#6272a4"
     :close-fg "#bfbfbf" :close-inactive-fg "#6272a4"
     :close-hover-bg "#44475a" :close-hover-fg "#ff5555"
     :modified-fg "#f1fa8c" :path-fg "#6272a4")
    (nord
     :label "Nord"
     :strip "#242933" :active-bg "#2e3440" :active-fg "#eceff4" :active-dim-fg "#d8dee9"
     :inactive-bg "#3b4252" :inactive-fg "#9aa5b9" :hover-bg "#434c5e"
     :accent "#88c0d0" :accent-dim "#616e88"
     :close-fg "#d8dee9" :close-inactive-fg "#7b88a1"
     :close-hover-bg "#4c566a" :close-hover-fg "#bf616a"
     :modified-fg "#ebcb8b" :path-fg "#7b88a1")
    (gruvbox-dark
     :label "Gruvbox Dark"
     :strip "#1d2021" :active-bg "#282828" :active-fg "#ebdbb2" :active-dim-fg "#d5c4a1"
     :inactive-bg "#32302f" :inactive-fg "#a89984" :hover-bg "#3c3836"
     :accent "#fabd2f" :accent-dim "#665c54"
     :close-fg "#d5c4a1" :close-inactive-fg "#7c6f64"
     :close-hover-bg "#504945" :close-hover-fg "#fb4934"
     :modified-fg "#fe8019" :path-fg "#7c6f64")
    (rose-pine
     :label "Rosé Pine"
     :strip "#12101e" :active-bg "#191724" :active-fg "#e0def4" :active-dim-fg "#908caa"
     :inactive-bg "#1f1d2e" :inactive-fg "#908caa" :hover-bg "#26233a"
     :accent "#ebbcba" :accent-dim "#6e6a86"
     :close-fg "#908caa" :close-inactive-fg "#6e6a86"
     :close-hover-bg "#403d52" :close-hover-fg "#eb6f92"
     :modified-fg "#f6c177" :path-fg "#6e6a86")
    (cyberpunk-neon
     :label "Cyberpunk Neon"
     :strip "#0b0c14" :active-bg "#131524" :active-fg "#eef2ff" :active-dim-fg "#94a3b8"
     :inactive-bg "#1a1d32" :inactive-fg "#7e8ab8" :hover-bg "#252946"
     :accent "#00f5d4" :accent-dim "#4b5582"
     :close-fg "#94a3b8" :close-inactive-fg "#5c6694"
     :close-hover-bg "#362042" :close-hover-fg "#ff2a85"
     :modified-fg "#ff2a85" :path-fg "#5c6694"))
  "Curated color palettes for `vtabs-theme'.")

(defun vtabs--palette ()
  "Return the color plist for active `vtabs-theme'."
  (or (alist-get vtabs-theme vtabs--themes)
      (alist-get 'catppuccin-mocha vtabs--themes)))

(defface vtabs-bar
  '((t :background "#11111b" :foreground "#9399b2"
       :box nil :underline nil :overline nil :height 0.92))
  "Face for the `vtabs' background strip."
  :group 'vtabs)

(defface vtabs-active
  '((t :inherit vtabs-bar :background "#1e1e2e" :foreground "#cdd6f4"
       :weight medium :box nil))
  "Face for the active tab in the selected window."
  :group 'vtabs)

(defface vtabs-active-inactive-window
  '((t :inherit vtabs-bar :background "#1e1e2e" :foreground "#a6adc8"
       :weight normal :box nil))
  "Face for the active tab in an unselected split window."
  :group 'vtabs)

(defface vtabs-inactive
  '((t :inherit vtabs-bar :background "#181825" :foreground "#9399b2"
       :weight normal :box nil))
  "Face for inactive tabs."
  :group 'vtabs)

(defface vtabs-hover
  '((t :inherit vtabs-bar :background "#262637" :foreground "#cdd6f4"
       :box nil))
  "Hover face for inactive tab body."
  :group 'vtabs)

(defface vtabs-active-hover
  '((t :inherit vtabs-active :background "#1e1e2e" :foreground "#cdd6f4"
       :box nil))
  "Hover face for active tab body."
  :group 'vtabs)

(defface vtabs-close-active
  '((t :inherit vtabs-active :foreground "#a6adc8" :box nil))
  "Face for the close button on an active tab."
  :group 'vtabs)

(defface vtabs-close-inactive
  '((t :inherit vtabs-inactive :foreground "#6c7086" :box nil))
  "Face for the close button on an inactive tab."
  :group 'vtabs)

(defface vtabs-close-hover
  '((t :inherit vtabs-bar :background "#45475a" :foreground "#f38ba8"
       :box nil))
  "Hover face for the close / modified button."
  :group 'vtabs)

(defface vtabs-modified-active
  '((t :inherit vtabs-active :foreground "#f9e2af" :box nil))
  "Face for the modified dot on an active tab."
  :group 'vtabs)

(defface vtabs-modified-inactive
  '((t :inherit vtabs-inactive :foreground "#f9e2af" :box nil))
  "Face for the modified dot on an inactive tab."
  :group 'vtabs)

(defface vtabs-path-active
  '((t :inherit vtabs-active :foreground "#6c7086" :weight normal :box nil))
  "Face for the parent folder hint on active disambiguated tabs."
  :group 'vtabs)

(defface vtabs-path-inactive
  '((t :inherit vtabs-inactive :foreground "#6c7086" :weight normal :box nil))
  "Face for the parent folder hint on inactive disambiguated tabs."
  :group 'vtabs)

(defface vtabs-separator
  '((t :inherit vtabs-bar :background "#11111b" :foreground "#11111b"
       :box nil))
  "Face for the 1px vertical separator between tabs."
  :group 'vtabs)

(defface vtabs-button
  '((t :inherit vtabs-bar :background "#11111b" :foreground "#9399b2"
       :box nil))
  "Face for +, ‹, › buttons on the tab strip."
  :group 'vtabs)

(defface vtabs-button-hover
  '((t :inherit vtabs-bar :background "#313244" :foreground "#cdd6f4"
       :box nil))
  "Hover face for +, ‹, › buttons on the tab strip."
  :group 'vtabs)

;;;; Cached Cairo SVG Engine

(defun vtabs--svg-supported-p ()
  "Return non-nil when current frame can render SVG images."
  (and (display-graphic-p) (image-type-available-p 'svg)))

(defun vtabs--svg-image (key width height body &rest props)
  "Return a cached SVG image descriptor for KEY with WIDTH, HEIGHT and BODY."
  (or (gethash (list key width height props) vtabs--svg-cache)
      (let* ((svg (format
                   "<svg xmlns='http://www.w3.org/2000/svg' width='%d' height='%d' viewBox='0 0 %d %d'>%s</svg>"
                   width height width height body))
             (img (apply #'create-image svg 'svg t :scale 1 :ascent 'center props)))
        (puthash (list key width height props) img vtabs--svg-cache))))

(defun vtabs--svg-string (key width height body &rest props)
  "Return a single-space string displaying cached SVG for KEY."
  (propertize " " 'display (apply #'vtabs--svg-image key width height body props)))

(defun vtabs--accent-bar-svg (width height accent)
  "Return top/bottom accent bar SVG on WIDTH x HEIGHT for ACCENT."
  (when accent
    (pcase vtabs-bar-style
      ('under (format "<rect x='0' y='%d' width='%d' height='2' fill='%s'/>" (- height 2) width accent))
      ('over  (format "<rect x='0' y='0' width='%d' height='2' fill='%s'/>" width accent))
      (_ ""))))

(defun vtabs--zigzag-points (w h left-p)
  "Return SVG polygon points for a 4-tooth zigzag edge of width W and height H."
  (let* ((teeth 4)
         (step (/ (float h) (* teeth 2)))
         (pts (if left-p
                  (list (format "%d,0" w))
                (list "0,0"))))
    (dotimes (i (1+ (* teeth 2)))
      (let ((y (round (* i step)))
            (x (if left-p
                   (if (zerop (mod i 2)) 5 1)
                 (if (zerop (mod i 2)) (- w 5) (- w 1)))))
        (push (format "%d,%d" x y) pts)))
    (push (if left-p (format "%d,%d" w h) (format "0,%d" h)) pts)
    (mapconcat #'identity (nreverse pts) " ")))

(defun vtabs--zigzag-stroke (w h left-p)
  "Return SVG polyline points for the sawtooth border on W x H."
  (let* ((teeth 4)
         (step (/ (float h) (* teeth 2)))
         (pts nil))
    (dotimes (i (1+ (* teeth 2)))
      (let ((y (round (* i step)))
            (x (if left-p
                   (if (zerop (mod i 2)) 5 1)
                 (if (zerop (mod i 2)) (- w 5) (- w 1)))))
        (push (format "%d,%d" x y) pts)))
    (mapconcat #'identity (nreverse pts) " ")))

(defun vtabs--left-cap (bg accent)
  "Return the left cap SVG string for tab background BG and ACCENT color."
  (let* ((h (max 18 vtabs-height))
         (strip (plist-get (vtabs--palette) :strip))
         (left-accent-p (and accent (eq vtabs-bar-style 'left)))
         (style (pcase vtabs-style
                  ('slant-left 'slant)
                  ('slant-right 'bar)
                  (s s))))
    (if (vtabs--svg-supported-p)
        (pcase style
          ('bar
           (let ((w (if left-accent-p 3 4)))
             (vtabs--svg-string
              (list 'lcap 'bar strip bg accent vtabs-bar-style h) w h
              (concat
               (format "<rect x='0' y='0' width='%d' height='%d' fill='%s'/>"
                       w h (if left-accent-p accent bg))
               (unless left-accent-p (or (vtabs--accent-bar-svg w h accent) ""))))))
          ('rounded
           (let ((w 10))
             (vtabs--svg-string
              (list 'lcap 'rounded strip bg accent vtabs-bar-style h) w h
              (concat
               (format "<rect width='%d' height='%d' fill='%s'/>" w h strip)
               (format "<path d='M0 %d V8 Q0 0 8 0 H%d V%d Z' fill='%s'/>" h w h bg)
               (cond
                (left-accent-p
                 (format "<path d='M1.2 %d V8 Q1.2 1.2 8 1.2 H%d' fill='none' stroke='%s' stroke-width='2.2'/>" h w accent))
                ((and accent (eq vtabs-bar-style 'over))
                 (format "<path d='M1 8 Q1 1 8 1 H%d' fill='none' stroke='%s' stroke-width='2'/>" w accent))
                ((and accent (eq vtabs-bar-style 'under))
                 (format "<rect x='0' y='%d' width='%d' height='2' fill='%s'/>" (- h 2) w accent))
                (t ""))))))
          ('chrome
           (let ((w 12))
             (vtabs--svg-string
              (list 'lcap 'chrome strip bg accent vtabs-bar-style h) w h
              (concat
               (format "<rect width='%d' height='%d' fill='%s'/>" w h strip)
               (format "<path d='M0 %d C4 %d 5 %d 5 8 C5 2 8 0 %d 0 V%d Z' fill='%s'/>"
                       h h (- h 4) w h bg)
               (cond
                (left-accent-p
                 (format "<path d='M1 %d C4 %d 5.5 %d 5.5 8 C5.5 2.5 8.5 1 %d 1' fill='none' stroke='%s' stroke-width='2.2'/>"
                         h h (- h 4) w accent))
                ((and accent (eq vtabs-bar-style 'over))
                 (format "<path d='M5.5 8 C5.5 2.5 8.5 1 %d 1' fill='none' stroke='%s' stroke-width='2'/>" w accent))
                ((and accent (eq vtabs-bar-style 'under))
                 (format "<rect x='0' y='%d' width='%d' height='2' fill='%s'/>" (- h 2) w accent))
                (t ""))))))
          ('slant
           (let ((w 12))
             (vtabs--svg-string
              (list 'lcap 'slant strip bg accent vtabs-bar-style h) w h
              (concat
               (format "<rect width='%d' height='%d' fill='%s'/>" w h strip)
               (format "<polygon points='10,0 %d,0 %d,%d 0,%d' fill='%s'/>" w w h h bg)
               (cond
                (left-accent-p
                 (format "<line x1='1' y1='%d' x2='10.5' y2='0.5' stroke='%s' stroke-width='2.2'/>" h accent))
                ((and accent (eq vtabs-bar-style 'over))
                 (format "<rect x='9' y='0' width='3' height='2' fill='%s'/>" accent))
                ((and accent (eq vtabs-bar-style 'under))
                 (format "<rect x='0' y='%d' width='%d' height='2' fill='%s'/>" (- h 2) w accent))
                (t ""))))))
          ('chamfer
           (let ((w 10))
             (vtabs--svg-string
              (list 'lcap 'chamfer strip bg accent vtabs-bar-style h) w h
              (concat
               (format "<rect width='%d' height='%d' fill='%s'/>" w h strip)
               (format "<polygon points='8,0 %d,0 %d,%d 0,%d 0,8' fill='%s'/>" w w h h bg)
               (cond
                (left-accent-p
                 (format "<polyline points='1.2,%d 1.2,8.4 8.4,1.2 %d,1.2' fill='none' stroke='%s' stroke-width='2.2'/>" h w accent))
                ((and accent (eq vtabs-bar-style 'over))
                 (format "<polyline points='0.8,8.4 8.2,1 %d,1' fill='none' stroke='%s' stroke-width='2'/>" w accent))
                ((and accent (eq vtabs-bar-style 'under))
                 (format "<rect x='0' y='%d' width='%d' height='2' fill='%s'/>" (- h 2) w accent))
                (t ""))))))
          ('wave
           (let ((w 14))
             (vtabs--svg-string
              (list 'lcap 'wave strip bg accent vtabs-bar-style h) w h
              (concat
               (format "<rect width='%d' height='%d' fill='%s'/>" w h strip)
               (format "<path d='M0 %d C6 %d 7 0 13 0 H%d V%d Z' fill='%s'/>" h h w h bg)
               (cond
                (left-accent-p
                 (format "<path d='M1 %d C6.5 %d 7.5 1 13 1 H%d' fill='none' stroke='%s' stroke-width='2.2'/>" h h w accent))
                ((and accent (eq vtabs-bar-style 'over))
                 (format "<path d='M1 %d C6.5 %d 7.5 1 13 1 H%d' fill='none' stroke='%s' stroke-width='2'/>" h h w accent))
                ((and accent (eq vtabs-bar-style 'under))
                 (format "<rect x='0' y='%d' width='%d' height='2' fill='%s'/>" (- h 2) w accent))
                (t ""))))))
          ('arrow
           (let ((w 11) (mid (/ h 2)))
             (vtabs--svg-string
              (list 'lcap 'arrow strip bg accent vtabs-bar-style h) w h
              (concat
               (format "<rect width='%d' height='%d' fill='%s'/>" w h strip)
               (format "<polygon points='0,0 %d,0 %d,%d 0,%d 9,%d' fill='%s'/>" w w h h mid bg)
               (cond
                (left-accent-p
                 (format "<polyline points='0.8,0 9.5,%d 0.8,%d' fill='none' stroke='%s' stroke-width='2.1'/>" mid h accent))
                ((and accent (eq vtabs-bar-style 'over))
                 (format "<rect x='0' y='0' width='%d' height='2' fill='%s'/>" w accent))
                ((and accent (eq vtabs-bar-style 'under))
                 (format "<rect x='0' y='%d' width='%d' height='2' fill='%s'/>" (- h 2) w accent))
                (t ""))))))
          ('chevron
           (let ((w 10) (mid (/ h 2)))
             (vtabs--svg-string
              (list 'lcap 'chevron strip bg accent vtabs-bar-style h) w h
              (concat
               (format "<rect width='%d' height='%d' fill='%s'/>" w h strip)
               (format "<polygon points='9,0 %d,0 %d,%d 9,%d 0,%d' fill='%s'/>" w w h h mid bg)
               (cond
                (left-accent-p
                 (format "<polyline points='9.5,0.6 1.2,%d 9.5,%d' fill='none' stroke='%s' stroke-width='2.1'/>" mid (1- h) accent))
                ((and accent (eq vtabs-bar-style 'over))
                 (format "<rect x='8' y='0' width='2' height='2' fill='%s'/>" accent))
                ((and accent (eq vtabs-bar-style 'under))
                 (format "<rect x='8' y='%d' width='2' height='2' fill='%s'/>" (- h 2) accent))
                (t ""))))))
          ('step
           (let ((w 10) (h1 (/ h 3)) (h2 (/ (* 2 h) 3)))
             (vtabs--svg-string
              (list 'lcap 'step strip bg accent vtabs-bar-style h) w h
              (concat
               (format "<rect width='%d' height='%d' fill='%s'/>" w h strip)
               (format "<polygon points='6,0 %d,0 %d,%d 0,%d 0,%d 3,%d 3,%d 6,%d' fill='%s'/>"
                       w w h h h2 h2 h1 h1 bg)
               (cond
                (left-accent-p
                 (format "<polyline points='1,%d 1,%d 4,%d 4,%d 7,%d 7,1 %d,1' fill='none' stroke='%s' stroke-width='2'/>"
                         h h2 h2 h1 h1 w accent))
                ((and accent (eq vtabs-bar-style 'over))
                 (format "<rect x='6' y='0' width='4' height='2' fill='%s'/>" accent))
                ((and accent (eq vtabs-bar-style 'under))
                 (format "<rect x='0' y='%d' width='%d' height='2' fill='%s'/>" (- h 2) w accent))
                (t ""))))))
          ('zigzag
           (let ((w 8))
             (vtabs--svg-string
              (list 'lcap 'zigzag strip bg accent vtabs-bar-style h) w h
              (concat
               (format "<rect width='%d' height='%d' fill='%s'/>" w h strip)
               (format "<polygon points='%s' fill='%s'/>" (vtabs--zigzag-points w h t) bg)
               (cond
                (left-accent-p
                 (format "<polyline points='%s' fill='none' stroke='%s' stroke-width='2'/>"
                         (vtabs--zigzag-stroke w h t) accent))
                ((and accent (eq vtabs-bar-style 'over))
                 (format "<rect x='4' y='0' width='4' height='2' fill='%s'/>" accent))
                ((and accent (eq vtabs-bar-style 'under))
                 (format "<rect x='1' y='%d' width='%d' height='2' fill='%s'/>" (- h 2) (1- w) accent))
                (t ""))))))
          (_ ""))
      (if left-accent-p (propertize "▎" 'face `(:foreground ,accent)) " "))))

(defun vtabs--right-cap (bg accent)
  "Return the right cap SVG string for tab background BG and ACCENT color."
  (let* ((h (max 18 vtabs-height))
         (strip (plist-get (vtabs--palette) :strip))
         (style (pcase vtabs-style
                  ('slant-left 'bar)
                  ('slant-right 'slant)
                  (s s))))
    (if (not (vtabs--svg-supported-p))
        ""
      (pcase style
        ('bar "")
        ('rounded
         (let ((w 10))
           (vtabs--svg-string
            (list 'rcap 'rounded strip bg accent vtabs-bar-style h) w h
            (concat
             (format "<rect width='%d' height='%d' fill='%s'/>" w h strip)
             (format "<path d='M0 0 H2 Q%d 0 %d 8 V%d H0 Z' fill='%s'/>" w w h bg)
             (cond
              ((and accent (eq vtabs-bar-style 'over))
               (format "<path d='M0 1 H2 Q%d 1 %d 8' fill='none' stroke='%s' stroke-width='2'/>" (1- w) (1- w) accent))
              ((and accent (eq vtabs-bar-style 'under))
               (format "<rect x='0' y='%d' width='%d' height='2' fill='%s'/>" (- h 2) w accent))
              (t ""))))))
        ('chrome
         (let ((w 12))
           (vtabs--svg-string
            (list 'rcap 'chrome strip bg accent vtabs-bar-style h) w h
            (concat
             (format "<rect width='%d' height='%d' fill='%s'/>" w h strip)
             (format "<path d='M0 0 C4 0 7 2 7 8 C7 %d 8 %d %d %d H0 Z' fill='%s'/>"
                     (- h 4) h w h bg)
             (cond
              ((and accent (eq vtabs-bar-style 'over))
               (format "<path d='M0 1 C3.5 1 6.5 2.5 6.5 8' fill='none' stroke='%s' stroke-width='2'/>" accent))
              ((and accent (eq vtabs-bar-style 'under))
               (format "<rect x='0' y='%d' width='%d' height='2' fill='%s'/>" (- h 2) w accent))
              (t ""))))))
        ('slant
         (let ((w 12))
           (vtabs--svg-string
            (list 'rcap 'slant strip bg accent vtabs-bar-style h) w h
            (concat
             (format "<rect width='%d' height='%d' fill='%s'/>" w h strip)
             (format "<polygon points='0,0 2,0 %d,%d 0,%d' fill='%s'/>" w h h bg)
             (cond
              ((and accent (eq vtabs-bar-style 'over))
               (format "<rect x='0' y='0' width='3' height='2' fill='%s'/>" accent))
              ((and accent (eq vtabs-bar-style 'under))
               (format "<rect x='0' y='%d' width='%d' height='2' fill='%s'/>" (- h 2) w accent))
              (t ""))))))
        ('chamfer
         (let ((w 10))
           (vtabs--svg-string
            (list 'rcap 'chamfer strip bg accent vtabs-bar-style h) w h
            (concat
             (format "<rect width='%d' height='%d' fill='%s'/>" w h strip)
             (format "<polygon points='0,0 2,0 %d,8 %d,%d 0,%d' fill='%s'/>" w w h h bg)
             (cond
              ((and accent (eq vtabs-bar-style 'over))
               (format "<polyline points='0,1 2.2,1 %d,8.4' fill='none' stroke='%s' stroke-width='2'/>" (- w 0.8) accent))
              ((and accent (eq vtabs-bar-style 'under))
               (format "<rect x='0' y='%d' width='%d' height='2' fill='%s'/>" (- h 2) w accent))
              (t ""))))))
        ('wave
         (let ((w 14))
           (vtabs--svg-string
            (list 'rcap 'wave strip bg accent vtabs-bar-style h) w h
            (concat
             (format "<rect width='%d' height='%d' fill='%s'/>" w h strip)
             (format "<path d='M0 0 H1 C7 0 8 %d %d %d H0 Z' fill='%s'/>" h w h bg)
             (cond
              ((and accent (eq vtabs-bar-style 'over))
               (format "<path d='M0 1 H1 C7 1 8 %d %d %d' fill='none' stroke='%s' stroke-width='2'/>" h (1- w) h accent))
              ((and accent (eq vtabs-bar-style 'under))
               (format "<rect x='0' y='%d' width='%d' height='2' fill='%s'/>" (- h 2) w accent))
              (t ""))))))
        ('arrow
         (let ((w 11) (mid (/ h 2)))
           (vtabs--svg-string
            (list 'rcap 'arrow strip bg accent vtabs-bar-style h) w h
            (concat
             (format "<rect width='%d' height='%d' fill='%s'/>" w h strip)
             (format "<polygon points='0,0 2,0 %d,%d 2,%d 0,%d' fill='%s'/>" w mid h h bg)
             (cond
              ((and accent (eq vtabs-bar-style 'over))
               (format "<rect x='0' y='0' width='3' height='2' fill='%s'/>" accent))
              ((and accent (eq vtabs-bar-style 'under))
               (format "<rect x='0' y='%d' width='3' height='2' fill='%s'/>" (- h 2) accent))
              (t ""))))))
        ('chevron
         (let ((w 10) (mid (/ h 2)))
           (vtabs--svg-string
            (list 'rcap 'chevron strip bg accent vtabs-bar-style h) w h
            (concat
             (format "<rect width='%d' height='%d' fill='%s'/>" w h strip)
             (format "<polygon points='0,0 1,0 %d,%d 1,%d 0,%d' fill='%s'/>" w mid h h bg)
             (cond
              ((and accent (eq vtabs-bar-style 'over))
               (format "<rect x='0' y='0' width='2' height='2' fill='%s'/>" accent))
              ((and accent (eq vtabs-bar-style 'under))
               (format "<rect x='0' y='%d' width='2' height='2' fill='%s'/>" (- h 2) accent))
              (t ""))))))
        ('step
         (let ((w 10) (h1 (/ h 3)) (h2 (/ (* 2 h) 3)))
           (vtabs--svg-string
            (list 'rcap 'step strip bg accent vtabs-bar-style h) w h
            (concat
             (format "<rect width='%d' height='%d' fill='%s'/>" w h strip)
             (format "<polygon points='0,0 4,0 4,%d 7,%d 7,%d %d,%d %d,%d 0,%d' fill='%s'/>"
                     h1 h1 h2 w h2 w h h bg)
             (cond
              ((and accent (eq vtabs-bar-style 'over))
               (format "<rect x='0' y='0' width='4' height='2' fill='%s'/>" accent))
              ((and accent (eq vtabs-bar-style 'under))
               (format "<rect x='0' y='%d' width='%d' height='2' fill='%s'/>" (- h 2) w accent))
              (t ""))))))
        ('zigzag
         (let ((w 8))
           (vtabs--svg-string
            (list 'rcap 'zigzag strip bg accent vtabs-bar-style h) w h
            (concat
             (format "<rect width='%d' height='%d' fill='%s'/>" w h strip)
             (format "<polygon points='%s' fill='%s'/>" (vtabs--zigzag-points w h nil) bg)
             (cond
              ((and accent (eq vtabs-bar-style 'over))
               (format "<rect x='0' y='0' width='4' height='2' fill='%s'/>" accent))
              ((and accent (eq vtabs-bar-style 'under))
               (format "<rect x='0' y='%d' width='%d' height='2' fill='%s'/>" (- h 2) (1- w) accent))
              (t ""))))))
        (_ "")))))

(defun vtabs--divider-string ()
  "Return vertical separator between tabs."
  (let ((h (max 18 vtabs-height))
        (strip (plist-get (vtabs--palette) :strip))
        (w (pcase vtabs-style
             ('arrow 0)
             ((or 'bar 'slant-right) 1)
             (_ 2))))
    (if (vtabs--svg-supported-p)
        (if (zerop w)
            ""
          (vtabs--svg-string
           (list 'divider strip w h) w h
           (format "<rect x='0' y='0' width='%d' height='%d' fill='%s'/>" w h strip)))
      (propertize "│" 'face 'vtabs-separator))))

(defun vtabs--ui-glyph (kind)
  "Return a UI icon string for KIND (`close', `modified', `new', `left', `right')."
  (if (vtabs--svg-supported-p)
      (pcase kind
        ('close
         (vtabs--svg-string
          'close 12 12
          "<path d='M3 3L9 9M9 3L3 9' stroke='currentColor' stroke-width='1.5' stroke-linecap='round'/>"))
        ('modified
         (vtabs--svg-string
          'modified 12 12
          "<circle cx='6' cy='6' r='3.5' fill='currentColor'/>"))
        ('new
         (vtabs--svg-string
          'new 14 14
          "<path d='M7 2.5V11.5M2.5 7H11.5' stroke='currentColor' stroke-width='1.5' stroke-linecap='round'/>"))
        ('left
         (vtabs--svg-string
          'left 12 12
          "<path d='M8 2.5L4.5 6L8 9.5' fill='none' stroke='currentColor' stroke-width='1.5' stroke-linecap='round' stroke-linejoin='round'/>"))
        ('right
         (vtabs--svg-string
          'right 12 12
          "<path d='M4.5 2.5L8 6L4.5 9.5' fill='none' stroke='currentColor' stroke-width='1.5' stroke-linecap='round' stroke-linejoin='round'/>")))
    (pcase kind
      ('close "×")
      ('modified "●")
      ('new " + ")
      ('left " ‹ ")
      ('right " › "))))

(defun vtabs--custom-icon-match (base mode)
  "Check `vtabs-custom-icon-alist' for BASE filename or MODE."
  (cl-loop for (match . spec) in vtabs-custom-icon-alist
           when (or (and (symbolp match) (provided-mode-derived-p mode match))
                    (and (stringp match) (string-match-p match base)))
           return spec))

(defun vtabs--file-icon-spec (buffer)
  "Return `(KIND . COLOR)' for BUFFER's filename, extension or mode."
  (let* ((file (buffer-file-name buffer))
         (buf-name (buffer-name buffer))
         (base (if file (file-name-nondirectory file) buf-name))
         (lbase (downcase base))
         (ext (when file (downcase (or (file-name-extension file) ""))))
         (mode (buffer-local-value 'major-mode buffer)))
    (or
     (vtabs--custom-icon-match base mode)
     (cond
      ((equal buf-name "*Mocha*") '(home . "#cba6f7"))
      ((equal buf-name "*scratch*") '(scratch . "#a6e3a1"))
      ((provided-mode-derived-p mode 'dired-mode) '(folder . "#f9e2af"))
      ((or (memq mode '(gnus-group-mode gnus-summary-mode gnus-article-mode
                        gnus-server-mode message-mode))
           (string-match-p "\\`\\*\\(Group\\|Summary\\|Article\\|Server\\)" buf-name))
       '(mail . "#89b4fa"))
      ((and (null file) (string-prefix-p "*" buf-name)) '(special . "#9399b2"))
      ;; Exact / special filenames
      ((or (string-match-p "\\`\\(dockerfile\\|containerfile\\)" lbase)
           (string-match-p "\\`docker-compose.*\\.ya?ml\\'" lbase)
           (equal lbase ".dockerignore")
           (eq mode 'dockerfile-mode))
       '(docker . "#89b4fa"))
      ((member lbase '(".gitignore" ".gitattributes" ".gitmodules" ".gitconfig" "commit_editmsg"))
       '(git . "#f38ba8"))
      ((or (member lbase '("makefile" "gnumakefile" "cmakelists.txt" "justfile" "meson.build"))
           (member ext '("mk" "cmake"))
           (provided-mode-derived-p mode 'makefile-mode))
       '(make . "#fab387"))
      ((member lbase '("cargo.toml" "cargo.lock")) '(rust . "#fab387"))
      ((member lbase '("go.mod" "go.sum")) '(go . "#89dceb"))
      ((member lbase '("gemfile" "rakefile")) '(ruby . "#f38ba8"))
      ((or (string-prefix-p ".env" lbase)
           (member lbase '(".editorconfig" ".npmrc" ".prettierrc" ".eslintrc")))
       '(config . "#a6adc8"))
      ((string-prefix-p "license" lbase) '(doc . "#f9e2af"))
      ;; Programming languages (ЯП)
      ((or (member ext '("rs")) (memq mode '(rust-mode rust-ts-mode))) '(rust . "#fab387"))
      ((or (member ext '("py" "pyi" "pyw" "ipynb")) (memq mode '(python-mode python-ts-mode))) '(python . "#89b4fa"))
      ((or (member ext '("ts" "mts" "cts")) (memq mode '(typescript-mode typescript-ts-mode))) '(ts . "#89b4fa"))
      ((or (member ext '("tsx")) (memq mode '(tsx-ts-mode))) '(react . "#74c7ec"))
      ((member ext '("jsx")) '(react . "#89dceb"))
      ((or (member ext '("js" "mjs" "cjs")) (memq mode '(js-mode js-ts-mode))) '(js . "#f9e2af"))
      ((or (member ext '("go")) (memq mode '(go-mode go-ts-mode))) '(go . "#89dceb"))
      ((or (member ext '("c" "h")) (memq mode '(c-mode c-ts-mode))) '(c . "#89b4fa"))
      ((or (member ext '("cpp" "cc" "cxx" "hpp" "hh" "hxx")) (memq mode '(c++-mode c++-ts-mode))) '(cpp . "#f38ba8"))
      ((or (member ext '("cs")) (memq mode '(csharp-mode csharp-ts-mode))) '(csharp . "#a6e3a1"))
      ((or (member ext '("java" "gradle")) (memq mode '(java-mode java-ts-mode))) '(java . "#f38ba8"))
      ((or (member ext '("kt" "kts")) (eq mode 'kotlin-mode)) '(kotlin . "#cba6f7"))
      ((or (member ext '("swift")) (eq mode 'swift-mode)) '(swift . "#fab387"))
      ((or (member ext '("lua")) (eq mode 'lua-mode)) '(lua . "#89b4fa"))
      ((or (member ext '("nix")) (equal lbase "flake.lock") (eq mode 'nix-mode)) '(nix . "#74c7ec"))
      ((or (member ext '("hs" "lhs" "cabal")) (eq mode 'haskell-mode)) '(haskell . "#cba6f7"))
      ((or (member ext '("el" "elc" "lisp" "scm" "clj" "cljs" "edn"))
           (memq mode '(emacs-lisp-mode lisp-mode scheme-mode clojure-mode)))
       '(elisp . "#cba6f7"))
      ((or (member ext '("rb" "erb")) (memq mode '(ruby-mode ruby-ts-mode))) '(ruby . "#f38ba8"))
      ((or (member ext '("php")) (eq mode 'php-mode)) '(php . "#b4befe"))
      ((or (member ext '("zig")) (eq mode 'zig-mode)) '(zig . "#f9e2af"))
      ((or (member ext '("sh" "bash" "zsh" "fish"))
           (member lbase '(".bashrc" ".zshrc" ".profile" ".bash_profile"))
           (memq mode '(sh-mode bash-ts-mode)))
       '(shell . "#a6e3a1"))
      ((or (member ext '("sql" "sqlite" "db")) (eq mode 'sql-mode)) '(sql . "#f9e2af"))
      ((member ext '("graphql" "gql")) '(graphql . "#f5c2e7"))
      ;; Markup & Styles (ЯР / веб)
      ((member ext '("vue")) '(vue . "#a6e3a1"))
      ((member ext '("svelte")) '(svelte . "#fab387"))
      ((or (member ext '("html" "htm" "ejs" "hbs" "pug" "twig"))
           (memq mode '(html-mode mhtml-mode web-mode)))
       '(html . "#fab387"))
      ((or (member ext '("scss" "sass")) (eq mode 'scss-mode)) '(scss . "#f5c2e7"))
      ((or (member ext '("css" "less" "styl")) (memq mode '(css-mode css-ts-mode))) '(css . "#89b4fa"))
      ((or (member ext '("md" "markdown" "mdx")) (memq mode '(markdown-mode gfm-mode))) '(markdown . "#89b4fa"))
      ((or (member ext '("org")) (eq mode 'org-mode)) '(org . "#94e2d5"))
      ((or (member ext '("tex" "sty" "cls" "bib")) (memq mode '(tex-mode latex-mode LaTeX-mode))) '(latex . "#94e2d5"))
      ((or (member ext '("xml" "xsd" "xsl" "plist" "xhtml")) (memq mode '(nxml-mode xml-mode))) '(xml . "#fab387"))
      ((member ext '("svg")) '(svg . "#f9e2af"))
      ((member ext '("typ" "rst" "adoc")) '(doc . "#74c7ec"))
      ((member ext '("txt" "log")) '(doc . "#cdd6f4"))
      ;; Data, Config & Tooling
      ((or (member ext '("json" "jsonc" "json5")) (memq mode '(json-mode json-ts-mode))) '(json . "#f9e2af"))
      ((or (member ext '("yml" "yaml")) (memq mode '(yaml-mode yaml-ts-mode))) '(yaml . "#f38ba8"))
      ((or (member ext '("toml")) (memq mode '(toml-mode conf-toml-mode))) '(toml . "#fab387"))
      ((or (member ext '("diff" "patch")) (eq mode 'diff-mode)) '(diff . "#a6e3a1"))
      ((or (member ext '("png" "jpg" "jpeg" "webp" "gif" "bmp" "ico")) (eq mode 'image-mode)) '(image . "#f5c2e7"))
      ((or (member ext '("ini" "conf" "cfg")) (provided-mode-derived-p mode 'conf-mode)) '(config . "#a6adc8"))
      (t '(file . "#a6adc8"))))))

(defun vtabs--file-icon-svg (kind color)
  "Return pure-vector SVG body for file icon KIND with COLOR on a 16x16 canvas."
  (pcase kind
    ('home
     (format "<path d='M8 2L2 7v7h4v-4.2h4V14h4V7L8 2z' fill='%s'/>" color))
    ('scratch
     (format "<path d='M11.6 2.2l2.2 2.2-7.8 7.8-3 .8.8-3 7.8-7.8z' fill='none' stroke='%s' stroke-width='1.4' stroke-linejoin='round'/>" color))
    ('folder
     (format "<path d='M2 4c0-.6.4-1 1-1h3.3l1.4 1.5H13c.6 0 1 .4 1 1V12c0 .6-.4 1-1 1H3c-.6 0-1-.4-1-1V4z' fill='%s'/>" color))
    ('special
     (format "<rect x='2' y='3' width='12' height='10' rx='1.6' fill='none' stroke='%s' stroke-width='1.3'/><path d='M4.5 6.4L6.8 8 4.5 9.6M8 10h3.2' fill='none' stroke='%s' stroke-width='1.3' stroke-linecap='round' stroke-linejoin='round'/>" color color))
    ('mail
     (format "<rect x='2' y='3.2' width='12' height='9.6' rx='1.5' fill='none' stroke='%s' stroke-width='1.3'/><path d='M2.4 4.2L8 8.6l5.6-4.4' fill='none' stroke='%s' stroke-width='1.3' stroke-linecap='round' stroke-linejoin='round'/>" color color))
    ;; ЯП (Programming languages)
    ('rust
     (format "<circle cx='8' cy='8' r='3.3' fill='none' stroke='%s' stroke-width='2'/><path d='M8 1.5v2M8 12.5v2M1.5 8h2M12.5 8h2M3.4 3.4l1.4 1.4M11.2 11.2l1.4 1.4M12.6 3.4l-1.4 1.4M4.8 11.2l-1.4 1.4' stroke='%s' stroke-width='1.7' stroke-linecap='round'/>" color color))
    ('python
     (concat
      (format "<path d='M8 2c-2.3 0-2.1 1-2.1 2.2v1.3h3.6v.7H4.4C2.9 6.2 2 7.2 2 9s.9 2.8 2.4 2.8h1.1V10c0-1.1.9-2 2-2h3c.9 0 1.6-.7 1.6-1.6V4.2C12.1 2.8 10.6 2 8 2z' fill='%s'/>" color)
      "<path d='M8 14c2.3 0 2.1-1 2.1-2.2v-1.3H6.5v-.7h5.1c1.5 0 2.4-1 2.4-2.8s-.9-2.8-2.4-2.8h-1.1V6c0 1.1-.9 2-2 2h-3C4.6 8 3.9 8.7 3.9 9.6v2.2C3.9 13.2 5.4 14 8 14z' fill='#f9e2af'/>"
      "<circle cx='6.8' cy='3.6' r='.7' fill='#11111b'/><circle cx='9.2' cy='12.4' r='.7' fill='#11111b'/>"))
    ('ts
     (concat
      (format "<rect x='2' y='2' width='12' height='12' rx='2' fill='%s'/>" color)
      "<path d='M4.2 7h4.2M6.3 7v5M12.4 7.7c-.4-.5-1-.7-1.6-.7-.8 0-1.4.4-1.4 1.1 0 .7.6 1 1.4 1.2.9.2 1.6.5 1.6 1.4 0 .8-.7 1.3-1.7 1.3-.8 0-1.4-.3-1.8-.8' fill='none' stroke='#11111b' stroke-width='1.4' stroke-linecap='round' stroke-linejoin='round'/>"))
    ('js
     (concat
      (format "<rect x='2' y='2' width='12' height='12' rx='2' fill='%s'/>" color)
      "<path d='M7.2 7v3.6c0 .9-.5 1.4-1.4 1.4-.6 0-1.1-.2-1.4-.6M12.3 7.7c-.4-.5-1-.7-1.6-.7-.8 0-1.4.4-1.4 1.1 0 .7.6 1 1.4 1.2.9.2 1.6.5 1.6 1.4 0 .8-.7 1.3-1.7 1.3-.8 0-1.4-.3-1.8-.8' fill='none' stroke='#11111b' stroke-width='1.4' stroke-linecap='round' stroke-linejoin='round'/>"))
    ('react
     (format "<circle cx='8' cy='8' r='1.3' fill='%s'/><ellipse cx='8' cy='8' rx='6.2' ry='2.3' fill='none' stroke='%s' stroke-width='1.1'/><ellipse cx='8' cy='8' rx='6.2' ry='2.3' transform='rotate(60 8 8)' fill='none' stroke='%s' stroke-width='1.1'/><ellipse cx='8' cy='8' rx='6.2' ry='2.3' transform='rotate(120 8 8)' fill='none' stroke='%s' stroke-width='1.1'/>" color color color color))
    ('go
     (concat
      (format "<rect x='1.5' y='3.5' width='13' height='9' rx='2.2' fill='%s'/>" color)
      "<path d='M6.8 6.4a2 2 0 1 0 0 3.2h.5V8.1H6.1' fill='none' stroke='#11111b' stroke-width='1.35' stroke-linecap='round' stroke-linejoin='round'/><ellipse cx='10.8' cy='8' rx='1.7' ry='2' fill='none' stroke='#11111b' stroke-width='1.35'/>"))
    ('c
     (concat
      (format "<polygon points='8,1.6 13.6,4.8 13.6,11.2 8,14.4 2.4,11.2 2.4,4.8' fill='%s'/>" color)
      "<path d='M10.3 6a2.6 2.6 0 1 0 0 4' fill='none' stroke='#11111b' stroke-width='1.8' stroke-linecap='round'/>"))
    ('cpp
     (concat
      (format "<polygon points='8,1.6 13.6,4.8 13.6,11.2 8,14.4 2.4,11.2 2.4,4.8' fill='%s'/>" color)
      "<path d='M7.8 6a2.3 2.3 0 1 0 0 4M9.6 8h2.6M10.9 6.7v2.6' fill='none' stroke='#11111b' stroke-width='1.4' stroke-linecap='round'/>"))
    ('csharp
     (concat
      (format "<polygon points='8,1.6 13.6,4.8 13.6,11.2 8,14.4 2.4,11.2 2.4,4.8' fill='%s'/>" color)
      "<path d='M7.6 6a2.3 2.3 0 1 0 0 4M9.6 6.4v3.2M11.3 6.4v3.2M8.9 7.3h3.1M8.9 8.7h3.1' fill='none' stroke='#11111b' stroke-width='1.2' stroke-linecap='round'/>"))
    ('java
     (format "<path d='M4 7.5h6.5v3a3 3 0 0 1-3 3H7a3 3 0 0 1-3-3v-3zM10.5 8h1.2a1.3 1.3 0 0 1 0 2.6h-1.2M6 5.2c0-.9.8-1 .8-1.9M8.5 5.2c0-.9.8-1 .8-1.9' fill='none' stroke='%s' stroke-width='1.3' stroke-linecap='round' stroke-linejoin='round'/>" color))
    ('kotlin
     (concat
      (format "<polygon points='2.5,2.5 13.5,2.5 8,8 13.5,13.5 2.5,13.5' fill='%s'/>" color)
      "<polygon points='2.5,2.5 9,2.5 2.5,9' fill='#fab387'/>"))
    ('swift
     (format "<path d='M12.8 11.4c.5-.9.7-2 .4-3.3-.6-2.5-2.6-4.5-4.7-5.6 1 1.6 1.4 3.4 1 5-1.7-1-3.5-2.5-5-4.2 1 2 2.5 3.8 4.4 5-1.9-.4-3.7-1.4-5.2-2.7 1.2 2 3.2 3.7 5.7 4.4-1.8.8-3.9.7-5.9-.3 2.2 2.3 5.7 3 8.5 1.8.9.4 1.8.9 2.3 1.5-.3-.9-.8-1.4-1.5-1.6z' fill='%s'/>" color))
    ('lua
     (format "<circle cx='7.2' cy='8.8' r='4.8' fill='%s'/><circle cx='9.3' cy='6.7' r='1.3' fill='#11111b'/><circle cx='12.8' cy='3.2' r='1.3' fill='%s'/>" color color))
    ('nix
     (format "<path d='M8 2v12M2.8 5l10.4 6M13.2 5L2.8 11M6.3 3.3L8 5l1.7-1.7M6.3 12.7L8 11l1.7 1.7' fill='none' stroke='%s' stroke-width='1.35' stroke-linecap='round' stroke-linejoin='round'/>" color))
    ('haskell
     (format "<path d='M2 4l3 4-3 4M5 4l3 4-3 4M8 8l3 4M9.3 6.2h4.2M10.5 9.2h3' fill='none' stroke='%s' stroke-width='1.45' stroke-linecap='round' stroke-linejoin='round'/>" color))
    ('elisp
     (format "<circle cx='8' cy='8' r='5.8' fill='none' stroke='%s' stroke-width='1.3'/><path d='M5.6 11.2L8.2 4.8l2.2 6.4M7.2 7.8l-1.6 3.4' fill='none' stroke='%s' stroke-width='1.4' stroke-linecap='round' stroke-linejoin='round'/>" color color))
    ('ruby
     (format "<polygon points='4.5,3 11.5,3 14,6.5 8,13.5 2,6.5' fill='none' stroke='%s' stroke-width='1.35' stroke-linejoin='round'/><path d='M2 6.5h12M4.5 3L6.2 6.5 8 13.5 9.8 6.5 11.5 3' fill='none' stroke='%s' stroke-width='1.1' stroke-linejoin='round'/>" color color))
    ('php
     (concat
      (format "<ellipse cx='8' cy='8' rx='6.4' ry='4.3' fill='%s'/>" color)
      "<path d='M6.3 10.2V5.8h2c1 0 1.6.5 1.6 1.3s-.6 1.3-1.6 1.3h-2' fill='none' stroke='#11111b' stroke-width='1.4' stroke-linecap='round' stroke-linejoin='round'/>"))
    ('zig
     (format "<path d='M3.2 4h9.6L4.2 12h8.6M2.2 6.5L4 4M12 12l1.8-2.5' fill='none' stroke='%s' stroke-width='1.7' stroke-linecap='round' stroke-linejoin='round'/>" color))
    ('shell
     (format "<rect x='2' y='3' width='12' height='10' rx='1.6' fill='none' stroke='%s' stroke-width='1.35'/><path d='M4.5 6.2L7 8 4.5 9.8M8 10h3.5' fill='none' stroke='%s' stroke-width='1.4' stroke-linecap='round' stroke-linejoin='round'/>" color color))
    ('sql
     (format "<ellipse cx='8' cy='4.2' rx='4.6' ry='1.7' fill='none' stroke='%s' stroke-width='1.3'/><path d='M3.4 4.2v7.6c0 .9 2.1 1.7 4.6 1.7s4.6-.8 4.6-1.7V4.2M3.4 8c0 .9 2.1 1.7 4.6 1.7s4.6-.8 4.6-1.7' fill='none' stroke='%s' stroke-width='1.3'/>" color color))
    ('graphql
     (format "<polygon points='8,2.2 13,5.1 13,10.9 8,13.8 3,10.9 3,5.1' fill='none' stroke='%s' stroke-width='1.2'/><polygon points='8,2.2 13,10.9 3,10.9' fill='none' stroke='%s' stroke-width='1.1'/><circle cx='8' cy='2.2' r='1.1' fill='%s'/><circle cx='13' cy='5.1' r='1.1' fill='%s'/><circle cx='13' cy='10.9' r='1.1' fill='%s'/><circle cx='8' cy='13.8' r='1.1' fill='%s'/><circle cx='3' cy='10.9' r='1.1' fill='%s'/><circle cx='3' cy='5.1' r='1.1' fill='%s'/>" color color color color color color color color))
    ;; ЯР и веб-разметка / стили (Markup & Styles)
    ('html
     (concat
      (format "<polygon points='2.5,2.2 13.5,2.2 12.5,12.2 8,13.8 3.5,12.2' fill='%s'/>" color)
      "<path d='M10.5 5.2H5.5l.3 2.5h4.4l-.4 3-1.8.6-1.8-.6-.1-1.1' fill='none' stroke='#11111b' stroke-width='1.35' stroke-linecap='round' stroke-linejoin='round'/>"))
    ('css
     (format "<path d='M6 3L4.8 13M11.2 3L10 13M3 6h10.5M2.5 10H13' fill='none' stroke='%s' stroke-width='1.6' stroke-linecap='round'/>" color))
    ('scss
     (format "<path d='M11 4.8c-.7-.8-2-1-3-.7-1.2.3-1.9 1.3-1.5 2.2.4.9 1.6 1.2 2.8 1.5 1.3.3 2.2 1 2 2.2-.2 1.2-1.5 2-3.1 2-1.4 0-2.6-.6-3.2-1.5' fill='none' stroke='%s' stroke-width='1.65' stroke-linecap='round'/>" color))
    ('vue
     (concat
      (format "<polygon points='1.8,3 4.8,3 8,8.6 11.2,3 14.2,3 8,13.6' fill='%s'/>" color)
      "<polygon points='4.8,3 6.8,3 8,5.1 9.2,3 11.2,3 8,8.6' fill='#94e2d5'/>"))
    ('svelte
     (format "<path d='M11.2 3.3c-1.4-.9-3.4-.6-4.5.7L4.4 6.6c-.8 1-.7 2.4.2 3.2.5.4 1.1.6 1.7.6-.2.4-.1.9.2 1.2.8.8 2.2.9 3.1 0l2.2-2.4c.9-1 .8-2.6-.2-3.5-.6-.5-1.3-.7-2-.6.2-.4.1-.9-.3-1.2l1.9-.6z' fill='none' stroke='%s' stroke-width='1.45' stroke-linejoin='round'/>" color))
    ('markdown
     (concat
      (format "<rect x='1.6' y='3.5' width='12.8' height='9' rx='1.6' fill='none' stroke='%s' stroke-width='1.3'/>" color)
      (format "<path d='M3.7 10V6l1.8 2.3L7.3 6v4M10.7 6v3.7M9.3 8.4l1.4 1.5 1.4-1.5' fill='none' stroke='%s' stroke-width='1.25' stroke-linecap='round' stroke-linejoin='round'/>" color)))
    ('org
     (format "<path d='M8 2.2v11.6M3 5.1l10 5.8M13 5.1L3 10.9' fill='none' stroke='%s' stroke-width='1.55' stroke-linecap='round'/><circle cx='8' cy='8' r='2.1' fill='#11111b' stroke='%s' stroke-width='1.3'/>" color color))
    ('latex
     (format "<path d='M3 3.5h5.2M5.6 3.5v8.2M8.4 6.5h4.2l-2.4 3 2.4 3H8.4' fill='none' stroke='%s' stroke-width='1.45' stroke-linecap='round' stroke-linejoin='round'/>" color))
    ('xml
     (format "<path d='M5 4.3L2 8l3 3.7M11 4.3L14 8l-3 3.7M9 3.4L7 12.6' fill='none' stroke='%s' stroke-width='1.45' stroke-linecap='round' stroke-linejoin='round'/>" color))
    ('svg
     (format "<polygon points='8,2.2 13.5,8 8,13.8 2.5,8' fill='none' stroke='%s' stroke-width='1.3'/><circle cx='8' cy='2.2' r='1.3' fill='%s'/><circle cx='13.5' cy='8' r='1.3' fill='%s'/><circle cx='8' cy='13.8' r='1.3' fill='%s'/><circle cx='2.5' cy='8' r='1.3' fill='%s'/>" color color color color color))
    ;; Конфиги, данные, сборка, медиа (Data, Config & Tooling)
    ('json
     (format "<path d='M5.8 3C4.4 3 4.2 4 4.2 5v1.5c0 .7-.6 1.5-1.4 1.5.8 0 1.4.8 1.4 1.5V11c0 1 .2 2 1.6 2M10.2 3c1.4 0 1.6 1 1.6 2v1.5c0 .7.6 1.5 1.4 1.5-.8 0-1.4.8-1.4 1.5V11c0 1-.2 2-1.6 2' fill='none' stroke='%s' stroke-width='1.45' stroke-linecap='round'/>" color))
    ('yaml
     (format "<path d='M3.2 4.5h3.5M7.5 4.5h5.3M5 8h3M9 8h3.8M5 11.5h2.5M8.5 11.5h4.3' fill='none' stroke='%s' stroke-width='1.45' stroke-linecap='round'/>" color))
    ('toml
     (format "<path d='M5.2 3H3v10h2.2M10.8 3H13v10h-2.2M6 5.5h4M8 5.5v5.5' fill='none' stroke='%s' stroke-width='1.45' stroke-linecap='round' stroke-linejoin='round'/>" color))
    ('docker
     (format "<path d='M2 9h11.5c-.3 2.5-2.1 4-4.8 4H5.8C3.5 13 2 11.4 2 9z' fill='%s'/><rect x='4' y='6.2' width='2' height='2' fill='%s'/><rect x='6.7' y='6.2' width='2' height='2' fill='%s'/><rect x='9.4' y='6.2' width='2' height='2' fill='%s'/><rect x='6.7' y='3.5' width='2' height='2' fill='%s'/>" color color color color color))
    ('git
     (format "<circle cx='5' cy='3.8' r='1.5' fill='none' stroke='%s' stroke-width='1.3'/><circle cx='5' cy='12.2' r='1.5' fill='none' stroke='%s' stroke-width='1.3'/><circle cx='11.2' cy='6.4' r='1.5' fill='none' stroke='%s' stroke-width='1.3'/><path d='M5 5.3v5.4M5 9.5c0-1.8 6.2-.8 6.2-1.6' fill='none' stroke='%s' stroke-width='1.35' stroke-linecap='round'/>" color color color color))
    ('make
     (format "<path d='M10.8 3.2a2.8 2.8 0 0 0-3.5 3.5l-4.1 4.1a1.1 1.1 0 0 0 1.6 1.6l4.1-4.1a2.8 2.8 0 0 0 3.5-3.5l-1.5 1.5-1.6-1.6 1.5-1.5z' fill='none' stroke='%s' stroke-width='1.35' stroke-linejoin='round'/>" color))
    ('diff
     (format "<path d='M5.5 3.5v4M3.5 5.5h4' stroke='#a6e3a1' stroke-width='1.55' stroke-linecap='round'/><path d='M8.5 10.5h4' stroke='#f38ba8' stroke-width='1.55' stroke-linecap='round'/>"))
    ('image
     (format "<rect x='2' y='3' width='12' height='10' rx='1.5' fill='none' stroke='%s' stroke-width='1.3'/><circle cx='5.5' cy='6' r='1.1' fill='%s'/><path d='M3.2 11.5l3-3.2 2.1 2 1.8-2.3 2.7 3.5' fill='none' stroke='%s' stroke-width='1.25' stroke-linecap='round' stroke-linejoin='round'/>" color color color))
    ('config
     (format "<path d='M2.8 4.5h10.4M2.8 8h10.4M2.8 11.5h10.4' stroke='%s' stroke-width='1.35' stroke-linecap='round'/><circle cx='5.5' cy='4.5' r='1.3' fill='%s'/><circle cx='10.2' cy='8' r='1.3' fill='%s'/><circle cx='6.8' cy='11.5' r='1.3' fill='%s'/>" color color color color))
    ('doc
     (format "<rect x='3' y='2' width='10' height='12' rx='1.4' fill='none' stroke='%s' stroke-width='1.3'/><path d='M5.2 5.4h5.6M5.2 8h5.6M5.2 10.6h3.6' stroke='%s' stroke-width='1.25' stroke-linecap='round'/>" color color))
    (_
     (format "<path d='M4 2h5l3 3v9H4V2z' fill='none' stroke='%s' stroke-width='1.3' stroke-linejoin='round'/><path d='M9 2v3h3' fill='none' stroke='%s' stroke-width='1.2' stroke-linejoin='round'/>" color color))))

(defun vtabs--file-icon (buffer)
  "Return a propertized icon string for BUFFER, or empty string."
  (if (and vtabs-show-icons (vtabs--svg-supported-p))
      (pcase-let ((`(,kind . ,color) (vtabs--file-icon-spec buffer)))
        (concat (vtabs--svg-string
                 (list 'file-icon kind color) 16 16
                 (vtabs--file-icon-svg kind color))
                " "))
    ""))

;;;; Buffer Filtering & Labels

(defun vtabs--entry-matches-name-p (entry name)
  "Return non-nil if rule ENTRY matches buffer NAME."
  (if (string-prefix-p "re:" entry)
      (string-match-p (substring entry 3) name)
    (equal name entry)))

(defun vtabs-buffer-visible-p (buffer)
  "Return non-nil if BUFFER should appear as a tab."
  (when (buffer-live-p buffer)
    (let ((name (buffer-name buffer))
          (mode (buffer-local-value 'major-mode buffer)))
      (unless (or (seq-some (lambda (re) (string-match-p re name))
                            vtabs-excluded-buffer-regexps)
                  (memq mode vtabs-excluded-modes)
                  (buffer-local-value 'tab-line-exclude buffer)
                  (get mode 'tab-line-exclude)
                  (seq-some (lambda (entry) (vtabs--entry-matches-name-p entry name))
                            vtabs-excluded-special-buffers))
        (or (seq-some (lambda (entry) (vtabs--entry-matches-name-p entry name))
                      vtabs-included-special-buffers)
            (seq-some (lambda (m) (provided-mode-derived-p mode m))
                      vtabs-included-modes)
            (buffer-file-name buffer)
            (provided-mode-derived-p mode 'dired-mode)
            vtabs-show-special-buffers)))))

(defun vtabs--filter-buffers (buffers)
  "Filter BUFFERS keeping only those matching `vtabs-buffer-visible-p'."
  (seq-filter #'vtabs-buffer-visible-p buffers))

(defun vtabs--tab-buffer (tab)
  "Extract the buffer object from TAB."
  (if (bufferp tab) tab (cdr (assq 'buffer tab))))

(defun vtabs--base-label (buffer)
  "Return the un-uniquified display name for BUFFER."
  (if-let* ((file (buffer-file-name buffer)))
      (file-name-nondirectory file)
    (buffer-name buffer)))

(defun vtabs--parent-hint (buffer)
  "Return parent directory name for disambiguating BUFFER, or nil."
  (when-let* ((file (buffer-file-name buffer))
              (dir (file-name-directory file))
              (parent (file-name-nondirectory (directory-file-name dir))))
    (unless (string-empty-p parent)
      parent)))

(defun vtabs--duplicate-base-p (buffer tabs)
  "Return non-nil when another tab in TABS shares BUFFER's base name."
  (let ((base (vtabs--base-label buffer))
        (count 0))
    (dolist (other tabs)
      (when-let* ((obuf (vtabs--tab-buffer other)))
        (when (equal (vtabs--base-label obuf) base)
          (setq count (1+ count)))))
    (> count 1)))

(defun vtabs--truncate-label (str max-width)
  "Truncate STR to MAX-WIDTH characters with ellipsis if needed."
  (if (<= (string-width str) max-width)
      str
    (truncate-string-to-width str max-width nil nil "…")))

;;;; Formatting & Caching

(defvar vtabs-tab-map)
(defvar vtabs-close-map)

(defun vtabs--cache-key (tabs)
  "Compute a cache key for TABS tracking current buffer, edits and settings."
  (list
   tabs
   ;; nth 1: current window buffer name (also checked by `tab-line-format')
   (buffer-name (window-buffer))
   ;; nth 2: hscroll state (also checked by `tab-line-format')
   (window-parameter nil 'tab-line-hscroll)
   ;; active buffer object itself (in case two buffers share/swap names)
   (window-buffer)
   (mode-line-window-selected-p)
   (mapcar (lambda (tab)
             (let ((buf (vtabs--tab-buffer tab)))
               (if (buffer-live-p buf)
                   (list buf
                         (buffer-name buf)
                         (and (buffer-file-name buf) (buffer-modified-p buf)))
                 tab)))
           tabs)
   vtabs-style
   vtabs-bar-style
   vtabs-theme
   vtabs-show-special-buffers
   vtabs-included-special-buffers
   vtabs-excluded-special-buffers
   vtabs-included-modes
   vtabs-show-icons
   vtabs-height
   vtabs-max-label-width
   vtabs-show-new-button
   (display-graphic-p)))

(defun vtabs--format-tab (tab tabs)
  "Format TAB among TABS in VS Code / Centaur style."
  (let* ((buffer (vtabs--tab-buffer tab))
         (selected-p (if (bufferp tab)
                         (eq tab (window-buffer))
                       (cdr (assq 'selected tab))))
         (win-selected-p (mode-line-window-selected-p))
         (modified-p (and (buffer-live-p buffer)
                          (buffer-file-name buffer)
                          (buffer-modified-p buffer)))
         (palette (vtabs--palette))
         (tab-bg (plist-get palette (if selected-p :active-bg :inactive-bg)))
         (accent-color (cond
                        ((eq vtabs-bar-style 'none) nil)
                        ((and selected-p win-selected-p) (plist-get palette :accent))
                        (selected-p (plist-get palette :accent-dim))
                        (t nil)))
         (bar-overlay (when accent-color
                        (pcase vtabs-bar-style
                          ('under `(:underline (:color ,accent-color :position t)))
                          ('over  `(:overline ,accent-color))
                          (_ nil))))
         (base-body-face (cond
                          ((and selected-p win-selected-p) 'vtabs-active)
                          (selected-p 'vtabs-active-inactive-window)
                          (t 'vtabs-inactive)))
         (body-face (if bar-overlay (list bar-overlay base-body-face) base-body-face))
         (body-hover (if selected-p 'vtabs-active-hover 'vtabs-hover))
         (base-close-face (cond
                           ((and modified-p selected-p) 'vtabs-modified-active)
                           (modified-p 'vtabs-modified-inactive)
                           (selected-p 'vtabs-close-active)
                           (t 'vtabs-close-inactive)))
         (close-face (if bar-overlay (list bar-overlay base-close-face) base-close-face))
         (path-face (if selected-p 'vtabs-path-active 'vtabs-path-inactive))
         (base-name (if (buffer-live-p buffer) (vtabs--base-label buffer) "?"))
         (hint (when (and (buffer-live-p buffer)
                          (vtabs--duplicate-base-p buffer tabs))
                 (vtabs--parent-hint buffer)))
         (label-text (vtabs--truncate-label
                      (string-replace "%" "%%" base-name)
                      vtabs-max-label-width))
         (hint-text (when hint
                      (propertize (concat " · " (string-replace "%" "%%" hint))
                                  'face path-face)))
         (full-path (or (and (buffer-live-p buffer) (buffer-file-name buffer))
                        (and (buffer-live-p buffer) (buffer-name buffer))
                        ""))
         (icon-str (if (buffer-live-p buffer) (vtabs--file-icon buffer) ""))
         (help-str (if selected-p
                       full-path
                     (format "%s\nЛКМ — переключить · СКМ — закрыть · ПКМ — меню" full-path)))
         (left-cap (propertize (vtabs--left-cap tab-bg accent-color)
                               'face body-face
                               'keymap vtabs-tab-map
                               'pointer 'hand
                               'follow-link 'ignore
                               'help-echo help-str))
         (right-cap (let ((rc (vtabs--right-cap tab-bg accent-color)))
                      (if (string-empty-p rc)
                          ""
                        (propertize rc
                                    'face body-face
                                    'keymap vtabs-tab-map
                                    'pointer 'hand
                                    'follow-link 'ignore
                                    'help-echo help-str))))
         (body (propertize
                (concat " "
                        icon-str
                        label-text
                        (or hint-text "")
                        " ")
                'face body-face
                'mouse-face body-hover
                'keymap vtabs-tab-map
                'pointer 'hand
                'follow-link 'ignore
                'help-echo help-str))
         (close-glyph (vtabs--ui-glyph (if modified-p 'modified 'close)))
         (close-btn (propertize
                     (concat " " close-glyph " ")
                     'face close-face
                     'mouse-face 'vtabs-close-hover
                     'keymap vtabs-close-map
                     'pointer 'hand
                     'follow-link 'ignore
                     'help-echo (if modified-p
                                    "Закрыть буфер (есть несохранённые изменения)"
                                  "Закрыть буфер")))
         (full (concat left-cap body close-btn right-cap)))
    (add-text-properties 0 (length full) (list 'tab tab 'selected selected-p) full)
    full))

(defun vtabs--format-guard (orig-fn &rest args)
  "Hide `tab-line' in child frames (e.g. Corfu) and dedicated popup windows."
  (when (and (not (frame-parent))
             (not (window-dedicated-p)))
    (apply orig-fn args)))

;;;; Interactive Commands & Context Menu

(defun vtabs--event-tab-and-window (event)
  "Return `(TAB BUFFER WINDOW)' for mouse EVENT or current buffer."
  (if (consp event)
      (let* ((posnp (vtabs--event-start event))
             (str (car (posn-string posnp)))
             (tab (when str (tab-line--get-tab-property 'tab str)))
             (buf (when tab (vtabs--tab-buffer tab)))
             (win (posn-window posnp)))
        (list tab buf win))
    (list (tab-line--current-tab) (current-buffer) (selected-window))))

(defun vtabs--prune-buffer-from-windows (buffer)
  "Remove BUFFER from `tab-line-buffers' window parameter in all windows."
  (walk-windows
   (lambda (win)
     (when-let* ((bufs (window-parameter win 'tab-line-buffers)))
       (set-window-parameter win 'tab-line-buffers (delq buffer bufs)))
     (set-window-parameter win 'tab-line-cache nil))
   'no-mini t))

(defun vtabs-close-buffer (buffer &optional window)
  "Kill BUFFER and update WINDOW's tabs like VS Code."
  (when (buffer-live-p buffer)
    (let* ((win (or window (selected-window)))
           (was-shown (and (window-live-p win) (eq (window-buffer win) buffer)))
           (tabs (when (window-live-p win)
                   (with-selected-window win
                     (funcall tab-line-tabs-function))))
           (idx (seq-position tabs buffer (lambda (t1 b) (eq (vtabs--tab-buffer t1) b))))
           (remaining (delq buffer (copy-sequence
                                    (mapcar #'vtabs--tab-buffer tabs))))
           (next-buf (when remaining
                       (nth (min (or idx 0) (1- (length remaining))) remaining))))
      (kill-buffer buffer)
      (when (not (buffer-live-p buffer))
        (vtabs--prune-buffer-from-windows buffer)
        (when (and was-shown (window-live-p win))
          (with-selected-window win
            (let ((switch-to-buffer-obey-display-actions nil))
              (cond
               ((and (buffer-live-p next-buf)
                     (not (eq (window-buffer win) next-buf)))
                (switch-to-buffer next-buf))
               ((and (null remaining)
                     (not (vtabs-buffer-visible-p (window-buffer win)))
                     (functionp vtabs-fallback-buffer-function))
                (when-let* ((fallback (funcall vtabs-fallback-buffer-function)))
                  (switch-to-buffer fallback)))))))
        (vtabs--force-update t)))))

;;;###autoload
(defun vtabs-close-tab (&optional event)
  "Close the clicked or current tab by killing its buffer."
  (interactive (list last-nonmenu-event))
  (when (vtabs--track-tap event)
    (pcase-let ((`(,_tab ,buf ,win) (vtabs--event-tab-and-window event)))
      (when (buffer-live-p buf)
        (vtabs-close-buffer buf win)))))

;;;###autoload
(defun vtabs-close-other-tabs (&optional event)
  "Close all tabs in the window except the clicked or current tab."
  (interactive (list last-nonmenu-event))
  (pcase-let ((`(,_tab ,keep-buf ,win) (vtabs--event-tab-and-window event)))
    (when (window-live-p win)
      (let ((bufs (with-selected-window win
                    (mapcar #'vtabs--tab-buffer (funcall tab-line-tabs-function)))))
        (dolist (buf bufs)
          (unless (eq buf keep-buf)
            (vtabs-close-buffer buf win)))))))

;;;###autoload
(defun vtabs-close-tabs-to-right (&optional event)
  "Close all tabs to the right of the clicked or current tab."
  (interactive (list last-nonmenu-event))
  (pcase-let ((`(,_tab ,pivot-buf ,win) (vtabs--event-tab-and-window event)))
    (when (window-live-p win)
      (let* ((bufs (with-selected-window win
                     (mapcar #'vtabs--tab-buffer (funcall tab-line-tabs-function))))
             (tail (cdr (memq pivot-buf bufs))))
        (dolist (buf tail)
          (vtabs-close-buffer buf win))))))

;;;###autoload
(defun vtabs-close-saved-tabs (&optional event)
  "Close all unmodified tabs in the window."
  (interactive (list last-nonmenu-event))
  (pcase-let ((`(,_tab ,_buf ,win) (vtabs--event-tab-and-window event)))
    (when (window-live-p win)
      (let ((bufs (with-selected-window win
                    (mapcar #'vtabs--tab-buffer (funcall tab-line-tabs-function)))))
        (dolist (buf bufs)
          (when (and (buffer-live-p buf)
                     (not (and (buffer-file-name buf) (buffer-modified-p buf))))
            (vtabs-close-buffer buf win)))))))

;;;###autoload
(defun vtabs-split-right (&optional event)
  "Split the window vertically and show the clicked tab in the new window."
  (interactive (list last-nonmenu-event))
  (pcase-let ((`(,_tab ,buf ,win) (vtabs--event-tab-and-window event)))
    (when (and (window-live-p win) (buffer-live-p buf))
      (with-selected-window win
        (let ((new-win (split-window-right)))
          (select-window new-win)
          (switch-to-buffer buf))))))

;;;###autoload
(defun vtabs-copy-path (&optional event)
  "Copy the file path (or buffer name) of the clicked or current tab."
  (interactive (list last-nonmenu-event))
  (pcase-let ((`(,_tab ,buf ,_win) (vtabs--event-tab-and-window event)))
    (when (buffer-live-p buf)
      (let ((path (or (buffer-file-name buf) (buffer-name buf))))
        (kill-new path)
        (message "Скопировано: %s" path)))))

;;;; Live Settings & Persistence

(defvar vertico-mode)
(declare-function vertico--candidate "ext:vertico" (&optional hl))

(defconst vtabs--style-choices
  '((bar         . "Классическая (VS Code)")
    (rounded     . "Скруглённая")
    (chrome      . "Браузерная (Chrome)")
    (slant       . "Скошенная трапеция")
    (slant-left  . "Скос слева")
    (slant-right . "Ярлык папки (скос справа)")
    (chamfer     . "Срезанные углы (45°)")
    (wave        . "Волна")
    (arrow       . "Стрелка Powerline")
    (chevron     . "Шестиугольник")
    (step        . "Ступеньки")
    (zigzag      . "Зигзаг"))
  "Available tab shape styles and their Russian labels.")

(defconst vtabs--bar-style-choices
  '((left  . "Слева")
    (under . "Снизу")
    (over  . "Сверху")
    (none  . "Без полоски"))
  "Available active-bar positions and their Russian labels.")

(defun vtabs--save-option (symbol value)
  "Apply VALUE to SYMBOL and persist it in `custom-file' when writable."
  (vtabs--set-and-refresh symbol value)
  (when (or (null custom-file) (file-writable-p custom-file))
    (ignore-errors
      (let ((inhibit-message t))
        (customize-save-variable symbol value)))))

(defun vtabs--current-candidate ()
  "Return current minibuffer candidate string (Vertico-aware)."
  (if (and (bound-and-true-p vertico-mode)
           (fboundp 'vertico--candidate))
      (substring-no-properties (or (vertico--candidate) ""))
    (minibuffer-contents-no-properties)))

(defun vtabs--read-with-preview-fn (prompt collection apply-fn revert-fn
                                           &optional require-match default)
  "Read from COLLECTION with PROMPT, calling APPLY-FN on each candidate.
Calls REVERT-FN if the user aborts (e.g. via `C-g')."
  (let ((last-cand :vtabs-none)
        (confirmed nil)
        (table (lambda (string pred action)
                 (if (eq action 'metadata)
                     '(metadata (display-sort-function . identity)
                                (cycle-sort-function . identity))
                   (complete-with-action action collection string pred))))
        result)
    (cl-labels
        ((preview-fn ()
           (let ((cand (vtabs--current-candidate)))
             (unless (equal cand last-cand)
               (setq last-cand cand)
               (funcall apply-fn cand)
               (redisplay)))))
      (unwind-protect
          (progn
            (setq result
                  (minibuffer-with-setup-hook
                      (lambda ()
                        (add-hook 'post-command-hook #'preview-fn 90 t))
                    (completing-read prompt table nil require-match nil nil default)))
            (setq confirmed t)
            result)
        (unless confirmed
          (funcall revert-fn)
          (redisplay))))))

(defun vtabs--read-with-preview (prompt items option)
  "Read an item from ITEMS alist with PROMPT, previewing OPTION live.
Reverts OPTION to its original value if the user aborts (e.g. via `C-g')."
  (let* ((original (symbol-value option))
         (last-preview original)
         (picked (vtabs--read-with-preview-fn
                  prompt items
                  (lambda (cand)
                    (let ((val (cdr (assoc cand items))))
                      (when (and val (not (eq val last-preview)))
                        (setq last-preview val)
                        (vtabs--set-and-refresh option val))))
                  (lambda ()
                    (unless (eq (symbol-value option) original)
                      (vtabs--set-and-refresh option original)))
                  t)))
    (cdr (assoc picked items))))

;;;###autoload
(defun vtabs-set-style (&optional style)
  "Выбрать форму вкладок STYLE с живым предпросмотром и сохранить."
  (interactive)
  (let* ((items (mapcar (lambda (c)
                          (cons (format "%s — %s" (car c) (cdr c)) (car c)))
                        vtabs--style-choices))
         (chosen (or style
                     (vtabs--read-with-preview
                      (format "Форма вкладок (сейчас %s, C-g — отмена): " vtabs-style)
                      items 'vtabs-style))))
    (when (memq chosen (mapcar #'car vtabs--style-choices))
      (vtabs--save-option 'vtabs-style chosen)
      (message "Форма вкладок: %s (%s)"
               chosen (alist-get chosen vtabs--style-choices)))))

;;;###autoload
(defun vtabs-cycle-style ()
  "Переключить форму вкладок на следующую по кругу и сохранить."
  (interactive)
  (let* ((styles (mapcar #'car vtabs--style-choices))
         (pos (cl-position vtabs-style styles))
         (next (nth (mod (1+ (or pos 0)) (length styles)) styles)))
    (vtabs--save-option 'vtabs-style next)
    (message "Форма вкладок: %s (%s)"
             next (alist-get next vtabs--style-choices))))

;;;###autoload
(defun vtabs-set-bar-style (&optional bar-style)
  "Выбрать расположение полоски BAR-STYLE с живым предпросмотром."
  (interactive)
  (let* ((items (mapcar (lambda (c)
                          (cons (format "%s — %s" (car c) (cdr c)) (car c)))
                        vtabs--bar-style-choices))
         (chosen (or bar-style
                     (vtabs--read-with-preview
                      (format "Акцентная полоска (сейчас %s, C-g — отмена): " vtabs-bar-style)
                      items 'vtabs-bar-style))))
    (when (memq chosen (mapcar #'car vtabs--bar-style-choices))
      (vtabs--save-option 'vtabs-bar-style chosen)
      (message "Акцентная полоска: %s (%s)"
               chosen (alist-get chosen vtabs--bar-style-choices)))))

;;;###autoload
(defun vtabs-set-theme (&optional theme)
  "Выбрать цветовую тему THEME с живым предпросмотром и сохранить."
  (interactive)
  (let* ((items (mapcar (lambda (entry)
                          (cons (format "%s — %s" (car entry) (plist-get (cdr entry) :label))
                                (car entry)))
                        vtabs--themes))
         (chosen (or theme
                     (vtabs--read-with-preview
                      (format "Тема вкладок (сейчас %s, C-g — отмена): " vtabs-theme)
                      items 'vtabs-theme))))
    (when (assq chosen vtabs--themes)
      (vtabs--save-option 'vtabs-theme chosen)
      (message "Тема вкладок: %s (%s)"
               chosen (plist-get (alist-get chosen vtabs--themes) :label)))))

;;;###autoload
(defun vtabs-cycle-theme ()
  "Переключить цветовую тему вкладок на следующую по кругу и сохранить."
  (interactive)
  (let* ((themes (mapcar #'car vtabs--themes))
         (pos (cl-position vtabs-theme themes))
         (next (nth (mod (1+ (or pos 0)) (length themes)) themes)))
    (vtabs--save-option 'vtabs-theme next)
    (message "Тема вкладок: %s (%s)"
             next (plist-get (alist-get next vtabs--themes) :label))))

;;;###autoload
(defun vtabs-set-height (&optional height)
  "Установить высоту вкладок в пикселях (18–48) с живым предпросмотром."
  (interactive)
  (let* ((original vtabs-height)
         (last-preview original)
         (presets '(20 22 24 26 28 30 32 34 36 38 40 44 48))
         (items (mapcar (lambda (n) (cons (format "%d px" n) n)) presets))
         (parse-fn (lambda (cand)
                     (or (cdr (assoc cand items))
                         (when (string-match "\\`[[:space:]]*\\([0-9]+\\)" (or cand ""))
                           (let ((n (string-to-number (match-string 1 cand))))
                             (when (and (>= n 18) (<= n 48)) n))))))
         (val (or height
                  (let ((picked (vtabs--read-with-preview-fn
                                 (format "Высота вкладок (сейчас %d px, C-g — отмена): " vtabs-height)
                                 items
                                 (lambda (cand)
                                   (when-let* ((n (funcall parse-fn cand)))
                                     (unless (eql n last-preview)
                                       (setq last-preview n)
                                       (vtabs--set-and-refresh 'vtabs-height n))))
                                 (lambda ()
                                   (unless (eql vtabs-height original)
                                     (vtabs--set-and-refresh 'vtabs-height original)))
                                 nil)))
                    (or (funcall parse-fn picked) original)))))
    (setq val (min 48 (max 18 (round val))))
    (vtabs--save-option 'vtabs-height val)
    (message "Высота вкладок: %d px" val)))

;;;###autoload
(defun vtabs-set-max-label-width (&optional width)
  "Установить максимальную ширину названия (10–80) с живым предпросмотром."
  (interactive)
  (let* ((original vtabs-max-label-width)
         (last-preview original)
         (presets '(14 18 22 26 28 32 36 42 50 60))
         (items (mapcar (lambda (n) (cons (format "%d символов" n) n)) presets))
         (parse-fn (lambda (cand)
                     (or (cdr (assoc cand items))
                         (when (string-match "\\`[[:space:]]*\\([0-9]+\\)" (or cand ""))
                           (let ((n (string-to-number (match-string 1 cand))))
                             (when (and (>= n 10) (<= n 80)) n))))))
         (val (or width
                  (let ((picked (vtabs--read-with-preview-fn
                                 (format "Макс. ширина названия (сейчас %d, C-g — отмена): "
                                         vtabs-max-label-width)
                                 items
                                 (lambda (cand)
                                   (when-let* ((n (funcall parse-fn cand)))
                                     (unless (eql n last-preview)
                                       (setq last-preview n)
                                       (vtabs--set-and-refresh 'vtabs-max-label-width n))))
                                 (lambda ()
                                   (unless (eql vtabs-max-label-width original)
                                     (vtabs--set-and-refresh 'vtabs-max-label-width original)))
                                 nil)))
                    (or (funcall parse-fn picked) original)))))
    (setq val (min 80 (max 10 (round val))))
    (vtabs--save-option 'vtabs-max-label-width val)
    (message "Макс. ширина названия: %d символов" val)))

;;;###autoload
(defun vtabs-toggle-icons ()
  "Включить или выключить цветные SVG-иконки файлов и сохранить."
  (interactive)
  (vtabs--save-option 'vtabs-show-icons (not vtabs-show-icons))
  (message "Иконки файлов во вкладках: %s"
           (if vtabs-show-icons "включены" "выключены")))

;;;###autoload
(defun vtabs-toggle-new-button ()
  "Показать или скрыть кнопку «+» в конце вкладок и сохранить."
  (interactive)
  (vtabs--save-option 'vtabs-show-new-button (not vtabs-show-new-button))
  (message "Кнопка «+» во вкладках: %s"
           (if vtabs-show-new-button "показана" "скрыта")))

;;;###autoload
(defun vtabs-toggle-special-buffers ()
  "Toggle display of special (*...*) buffers in `vtabs'."
  (interactive)
  (vtabs--save-option 'vtabs-show-special-buffers
                            (not vtabs-show-special-buffers))
  (message "Служебные буферы во вкладках: %s"
           (if vtabs-show-special-buffers "показаны" "скрыты")))

(defconst vtabs--gnus-modes
  '(gnus-group-mode gnus-summary-mode gnus-article-mode
    gnus-server-mode message-mode)
  "Major modes used by Gnus mail/news buffers.")

(defun vtabs--gnus-enabled-p ()
  "Return non-nil when Gnus buffers are enabled in `vtabs'."
  (or (memq 'gnus-group-mode vtabs-included-modes)
      (member "*Group*" vtabs-included-special-buffers)))

(defun vtabs--scratch-enabled-p ()
  "Return non-nil when `*scratch*' is currently visible in `vtabs'."
  (and (not (seq-some (lambda (e) (vtabs--entry-matches-name-p e "*scratch*"))
                      vtabs-excluded-special-buffers))
       (or (seq-some (lambda (e) (vtabs--entry-matches-name-p e "*scratch*"))
                     vtabs-included-special-buffers)
           vtabs-show-special-buffers)))

(defun vtabs--buffer-candidates (&optional extra)
  "Return live non-internal buffer names plus EXTRA presets."
  (let* ((live (cl-loop for b in (buffer-list)
                        for n = (buffer-name b)
                        unless (string-prefix-p " " n)
                        collect n))
         (stars (seq-filter (lambda (n) (string-prefix-p "*" n)) live))
         (others (seq-remove (lambda (n) (string-prefix-p "*" n)) live)))
    (delete-dups (append stars extra others))))

(defun vtabs--apply-preview-lists (inc exc)
  "Temporarily set included INC and excluded EXC lists without saving."
  (setq vtabs-included-special-buffers inc
        vtabs-excluded-special-buffers exc)
  (when vtabs-mode
    (clrhash vtabs--svg-cache)
    (vtabs--force-update t)))

;;;###autoload
(defun vtabs-include-buffer (&optional name)
  "Всегда показывать буфер NAME (или шаблон \"re:...\") во вкладках."
  (interactive)
  (let* ((orig-inc (copy-sequence vtabs-included-special-buffers))
         (orig-exc (copy-sequence vtabs-excluded-special-buffers))
         (cur (buffer-name (current-buffer)))
         (default (when (string-prefix-p "*" cur) cur))
         (cands (vtabs--buffer-candidates
                 '("*scratch*" "*Group*" "*Messages*" "*Help*"
                   "*Warnings*" "*eshell*" "*vterm*")))
         (target
          (or name
              (vtabs--read-with-preview-fn
               "Показывать буфер (имя или re:шаблон, C-g — отмена): "
               cands
               (lambda (cand)
                 (if (and cand (not (string-empty-p cand)))
                     (vtabs--apply-preview-lists
                      (if (member cand orig-inc) orig-inc (append orig-inc (list cand)))
                      (delete cand (copy-sequence orig-exc)))
                   (vtabs--apply-preview-lists orig-inc orig-exc)))
               (lambda ()
                 (vtabs--apply-preview-lists orig-inc orig-exc))
               nil default))))
    (when (and target (not (string-empty-p target)))
      (vtabs--apply-preview-lists orig-inc orig-exc)
      (when (member target vtabs-excluded-special-buffers)
        (vtabs--save-option
         'vtabs-excluded-special-buffers
         (delete target (copy-sequence vtabs-excluded-special-buffers))))
      (unless (member target vtabs-included-special-buffers)
        (vtabs--save-option
         'vtabs-included-special-buffers
         (append vtabs-included-special-buffers (list target))))
      (message "Буфер добавлен в показываемые вкладки: %s" target))))

;;;###autoload
(defun vtabs-exclude-buffer (&optional name)
  "Всегда скрывать буфер NAME (или шаблон \"re:...\") из вкладок."
  (interactive)
  (let* ((orig-inc (copy-sequence vtabs-included-special-buffers))
         (orig-exc (copy-sequence vtabs-excluded-special-buffers))
         (cur (buffer-name (current-buffer)))
         (cands (vtabs--buffer-candidates
                 (copy-sequence vtabs-included-special-buffers)))
         (target
          (or name
              (vtabs--read-with-preview-fn
               "Исключить буфер (имя или re:шаблон, C-g — отмена): "
               cands
               (lambda (cand)
                 (if (and cand (not (string-empty-p cand)))
                     (vtabs--apply-preview-lists
                      (delete cand (copy-sequence orig-inc))
                      (if (member cand orig-exc) orig-exc (append orig-exc (list cand))))
                   (vtabs--apply-preview-lists orig-inc orig-exc)))
               (lambda ()
                 (vtabs--apply-preview-lists orig-inc orig-exc))
               nil cur))))
    (when (and target (not (string-empty-p target)))
      (vtabs--apply-preview-lists orig-inc orig-exc)
      (when (member target vtabs-included-special-buffers)
        (vtabs--save-option
         'vtabs-included-special-buffers
         (delete target (copy-sequence vtabs-included-special-buffers))))
      (unless (member target vtabs-excluded-special-buffers)
        (vtabs--save-option
         'vtabs-excluded-special-buffers
         (append vtabs-excluded-special-buffers (list target))))
      (message "Буфер исключён из вкладок: %s" target))))

;;;###autoload
(defun vtabs-exclude-tab (&optional event)
  "Скрыть нажатую или текущую вкладку из панели, не закрывая буфер."
  (interactive (list last-nonmenu-event))
  (pcase-let ((`(,_tab ,buf ,_win) (vtabs--event-tab-and-window event)))
    (when (buffer-live-p buf)
      (vtabs-exclude-buffer (buffer-name buf)))))

;;;###autoload
(defun vtabs-remove-buffer-rule (&optional entry)
  "Удалить пользовательское правило показа или исключения для буфера."
  (interactive)
  (let* ((orig-inc (copy-sequence vtabs-included-special-buffers))
         (orig-exc (copy-sequence vtabs-excluded-special-buffers))
         (inc (mapcar (lambda (n) (cons (format "[+ показывать] %s" n) (cons 'inc n)))
                      vtabs-included-special-buffers))
         (exc (mapcar (lambda (n) (cons (format "[- исключён]  %s" n) (cons 'exc n)))
                      vtabs-excluded-special-buffers))
         (all (append inc exc)))
    (cond
     ((null all)
      (message "Пользовательских правил для буферов нет"))
     (entry
      (when (member entry vtabs-included-special-buffers)
        (vtabs--save-option
         'vtabs-included-special-buffers
         (delete entry (copy-sequence vtabs-included-special-buffers))))
      (when (member entry vtabs-excluded-special-buffers)
        (vtabs--save-option
         'vtabs-excluded-special-buffers
         (delete entry (copy-sequence vtabs-excluded-special-buffers))))
      (message "Правило для буфера удалено: %s" entry))
     (t
      (let* ((picked (vtabs--read-with-preview-fn
                      "Удалить правило буфера (C-g — отмена): "
                      all
                      (lambda (cand)
                        (pcase (cdr (assoc cand all))
                          (`(inc . ,name)
                           (vtabs--apply-preview-lists
                            (delete name (copy-sequence orig-inc)) orig-exc))
                          (`(exc . ,name)
                           (vtabs--apply-preview-lists
                            orig-inc (delete name (copy-sequence orig-exc))))
                          (_ (vtabs--apply-preview-lists orig-inc orig-exc))))
                      (lambda ()
                        (vtabs--apply-preview-lists orig-inc orig-exc))
                      t))
             (pair (cdr (assoc picked all))))
        (vtabs--apply-preview-lists orig-inc orig-exc)
        (pcase pair
          (`(inc . ,name)
           (vtabs--save-option
            'vtabs-included-special-buffers
            (delete name (copy-sequence vtabs-included-special-buffers)))
           (message "Удалено из разрешённых: %s" name))
          (`(exc . ,name)
           (vtabs--save-option
            'vtabs-excluded-special-buffers
            (delete name (copy-sequence vtabs-excluded-special-buffers)))
           (message "Удалено из исключений: %s" name))))))))

;;;###autoload
(defun vtabs-toggle-gnus-buffers ()
  "Включить или выключить отображение буферов Gnus (*Group*, *Summary*, *Article*)."
  (interactive)
  (if (vtabs--gnus-enabled-p)
      (progn
        (vtabs--save-option
         'vtabs-included-modes
         (seq-remove (lambda (m) (memq m vtabs--gnus-modes))
                     vtabs-included-modes))
        (when (member "*Group*" vtabs-included-special-buffers)
          (vtabs--save-option
           'vtabs-included-special-buffers
           (delete "*Group*" (copy-sequence vtabs-included-special-buffers))))
        (message "Вкладки Gnus (*Group*, *Summary*, *Article*): скрыты"))
    (let ((modes (copy-sequence vtabs-included-modes)))
      (dolist (m vtabs--gnus-modes)
        (unless (memq m modes)
          (setq modes (append modes (list m)))))
      (vtabs--save-option 'vtabs-included-modes modes)
      (when (member "*Group*" vtabs-excluded-special-buffers)
        (vtabs--save-option
         'vtabs-excluded-special-buffers
         (delete "*Group*" (copy-sequence vtabs-excluded-special-buffers))))
      (message "Вкладки Gnus (*Group*, *Summary*, *Article*): показаны"))))

;;;###autoload
(defun vtabs-toggle-scratch-buffer ()
  "Показать или скрыть вкладку *scratch*."
  (interactive)
  (if (vtabs--scratch-enabled-p)
      (vtabs-exclude-buffer "*scratch*")
    (vtabs-include-buffer "*scratch*")))

;;;###autoload
(defun vtabs-manage-special-buffers ()
  "Интерактивное управление показом и исключением буферов в звёздочках."
  (interactive)
  (let* ((total (+ (length vtabs-included-special-buffers)
                   (length vtabs-excluded-special-buffers)))
         (actions
          (list
           (cons (format "Все служебные буферы по умолчанию [%s]"
                         (if vtabs-show-special-buffers "Показаны" "Скрыты"))
                 #'vtabs-toggle-special-buffers)
           (cons (format "Буферы Gnus (*Group*, *Summary*, *Article*) [%s]"
                         (if (vtabs--gnus-enabled-p) "Вкл" "Выкл"))
                 #'vtabs-toggle-gnus-buffers)
           (cons (format "Буфер *scratch* [%s]"
                         (if (vtabs--scratch-enabled-p) "Вкл" "Выкл"))
                 #'vtabs-toggle-scratch-buffer)
           (cons "Разрешить конкретный буфер (+ в белый список)…"
                 #'vtabs-include-buffer)
           (cons "Исключить конкретный буфер (- в чёрный список)…"
                 #'vtabs-exclude-buffer)
           (cons (format "Удалить правило буфера (всего: %d)…" total)
                 #'vtabs-remove-buffer-rule)
           (cons "Показать текущие правила буферов"
                 (lambda ()
                   (interactive)
                   (message "Разрешены: %S | Исключены: %S | Режимы: %S"
                            vtabs-included-special-buffers
                            vtabs-excluded-special-buffers
                            vtabs-included-modes)))))
         (choice (completing-read "Буферы в звёздочках (*…*): " actions nil t))
         (fn (cdr (assoc choice actions))))
    (when fn (call-interactively fn))))

;;;###autoload
(defun vtabs-reset-settings ()
  "Сбросить визуальные настройки `vtabs' к значениям по умолчанию."
  (interactive)
  (dolist (pair '((vtabs-style . bar)
                  (vtabs-bar-style . left)
                  (vtabs-theme . catppuccin-mocha)
                  (vtabs-height . 30)
                  (vtabs-max-label-width . 28)
                  (vtabs-show-icons . t)
                  (vtabs-show-new-button . t)
                  (vtabs-show-special-buffers . nil)
                  (vtabs-included-special-buffers . ("*Mocha*" "*scratch*"))
                  (vtabs-excluded-special-buffers . nil)
                  (vtabs-included-modes . nil)))
    (vtabs--save-option (car pair) (cdr pair)))
  (message "Настройки VTabs сброшены к значениям по умолчанию"))

;;;###autoload
(defun vtabs-settings ()
  "Интерактивное меню настройки `vtabs' без редактирования конфига."
  (interactive)
  (let* ((actions
          (list
           (cons (format "Форма вкладок [%s]" vtabs-style)
                 #'vtabs-set-style)
           (cons "Переключить форму по кругу"
                 #'vtabs-cycle-style)
           (cons (format "Акцентная полоска [%s]" vtabs-bar-style)
                 #'vtabs-set-bar-style)
           (cons (format "Тема вкладок [%s]" vtabs-theme)
                 #'vtabs-set-theme)
           (cons "Переключить тему по кругу"
                 #'vtabs-cycle-theme)
           (cons (format "Высота вкладок [%d px]" vtabs-height)
                 #'vtabs-set-height)
           (cons (format "Макс. ширина названия [%d]" vtabs-max-label-width)
                 #'vtabs-set-max-label-width)
           (cons (format "Иконки файлов [%s]" (if vtabs-show-icons "Вкл" "Выкл"))
                 #'vtabs-toggle-icons)
           (cons (format "Кнопка «+» [%s]" (if vtabs-show-new-button "Вкл" "Выкл"))
                 #'vtabs-toggle-new-button)
           (cons (format "Буферы в звёздочках (*…*) [+%d / -%d]"
                         (length vtabs-included-special-buffers)
                         (length vtabs-excluded-special-buffers))
                 #'vtabs-manage-special-buffers)
           (cons (format "Служебные буферы по умолчанию [%s]"
                         (if vtabs-show-special-buffers "Показаны" "Скрыты"))
                 #'vtabs-toggle-special-buffers)
           (cons "Открыть полный Customize"
                 (lambda () (interactive) (customize-group 'vtabs)))
           (cons "Сбросить настройки"
                 #'vtabs-reset-settings)))
         (choice (completing-read "Настройки VTabs: " actions nil t))
         (fn (cdr (assoc choice actions))))
    (when fn (call-interactively fn))))

;;;###autoload
(defun vtabs-new-tab ()
  "Open a file in a new tab."
  (interactive)
  (call-interactively #'find-file))

;;;###autoload
(defun vtabs-next-tab (&optional arg)
  "Switch to the ARGth next tab in the current window."
  (interactive "p")
  (tab-line-switch-to-next-tab nil (or arg 1)))

;;;###autoload
(defun vtabs-prev-tab (&optional arg)
  "Switch to the ARGth previous tab in the current window."
  (interactive "p")
  (tab-line-switch-to-prev-tab nil (or arg 1)))

(defun vtabs--build-special-buffers-menu ()
  "Build the special-buffers submenu for `vtabs--build-settings-menu'."
  (let ((sub (make-sparse-keymap "Буферы в звёздочках (*…*)")))
    (define-key-after sub [all-special]
      '(menu-item "Показывать все служебные буферы"
                  vtabs-toggle-special-buffers
                  :button (:toggle . vtabs-show-special-buffers)))
    (define-key-after sub [gnus]
      '(menu-item "Показывать Gnus (*Group*, *Summary*, *Article*)"
                  vtabs-toggle-gnus-buffers
                  :button (:toggle . (vtabs--gnus-enabled-p))))
    (define-key-after sub [scratch]
      '(menu-item "Показывать *scratch*"
                  vtabs-toggle-scratch-buffer
                  :button (:toggle . (vtabs--scratch-enabled-p))))
    (define-key-after sub [sep-sp1] '(menu-item "--"))
    (define-key-after sub [include]
      '(menu-item "Разрешить конкретный буфер…" vtabs-include-buffer))
    (define-key-after sub [exclude]
      '(menu-item "Исключить конкретный буфер…" vtabs-exclude-buffer))
    (define-key-after sub [remove-rule]
      '(menu-item "Убрать правило буфера…" vtabs-remove-buffer-rule))
    (define-key-after sub [manage]
      '(menu-item "Управление буферами (*…*)…" vtabs-manage-special-buffers))
    sub))

(defun vtabs--build-settings-menu ()
  "Build the nested settings submenu for `vtabs-tab-context-menu'."
  (let ((settings (make-sparse-keymap "Настройки вкладок"))
        (shapes (make-sparse-keymap "Форма вкладок"))
        (bars (make-sparse-keymap "Акцентная полоска"))
        (themes (make-sparse-keymap "Тема вкладок")))
    (dolist (c vtabs--style-choices)
      (let ((sym (car c))
            (label (cdr c)))
        (define-key-after shapes (vector sym)
          `(menu-item ,(format "%s (%s)" label sym)
                      ,(lambda () (interactive) (vtabs-set-style sym))
                      :button (:radio . (eq vtabs-style ',sym))))))
    (dolist (c vtabs--bar-style-choices)
      (let ((sym (car c))
            (label (cdr c)))
        (define-key-after bars (vector sym)
          `(menu-item ,(format "%s (%s)" label sym)
                      ,(lambda () (interactive) (vtabs-set-bar-style sym))
                      :button (:radio . (eq vtabs-bar-style ',sym))))))
    (dolist (entry vtabs--themes)
      (let ((sym (car entry))
            (label (plist-get (cdr entry) :label)))
        (define-key-after themes (vector sym)
          `(menu-item ,label
                      ,(lambda () (interactive) (vtabs-set-theme sym))
                      :button (:radio . (eq vtabs-theme ',sym))))))
    (define-key-after settings [shapes] `(menu-item "Форма вкладок" ,shapes))
    (define-key-after settings [bars] `(menu-item "Акцентная полоска" ,bars))
    (define-key-after settings [themes] `(menu-item "Тема вкладок" ,themes))
    (define-key-after settings [sep-s1] '(menu-item "--"))
    (define-key-after settings [icons]
      '(menu-item "Иконки файлов" vtabs-toggle-icons
                  :button (:toggle . vtabs-show-icons)))
    (define-key-after settings [new-btn]
      '(menu-item "Кнопка «+»" vtabs-toggle-new-button
                  :button (:toggle . vtabs-show-new-button)))
    (define-key-after settings [special-sub]
      `(menu-item "Буферы в звёздочках (*…*)" ,(vtabs--build-special-buffers-menu)))
    (define-key-after settings [sep-s2] '(menu-item "--"))
    (define-key-after settings [height]
      '(menu-item "Высота вкладок…" vtabs-set-height))
    (define-key-after settings [all]
      '(menu-item "Все настройки…" vtabs-settings))
    (define-key-after settings [reset]
      '(menu-item "Сбросить настройки" vtabs-reset-settings))
    settings))

(defun vtabs-tab-context-menu (&optional event)
  "Pop up the VS Code style context menu for a tab."
  (interactive "e")
  (let ((menu (make-sparse-keymap (propertize "Вкладка" 'hide t))))
    (define-key-after menu [close]
      '(menu-item "Закрыть вкладку" vtabs-close-tab
                  :help "Закрыть буфер (kill-buffer)"))
    (define-key-after menu [close-others]
      '(menu-item "Закрыть другие вкладки" vtabs-close-other-tabs
                  :help "Закрыть все остальные вкладки окна"))
    (define-key-after menu [close-right]
      '(menu-item "Закрыть вкладки справа" vtabs-close-tabs-to-right
                  :help "Закрыть все вкладки правее текущей"))
    (define-key-after menu [close-saved]
      '(menu-item "Закрыть сохранённые" vtabs-close-saved-tabs
                  :help "Закрыть все вкладки без несохранённых изменений"))
    (define-key-after menu [sep-1] '(menu-item "--"))
    (define-key-after menu [split-right]
      '(menu-item "Открыть справа в сплите" vtabs-split-right
                  :help "Разделить окно и открыть вкладку справа"))
    (define-key-after menu [copy-path]
      '(menu-item "Скопировать путь к файлу" vtabs-copy-path
                  :help "Скопировать полный путь в буфер обмена"))
    (define-key-after menu [exclude-tab]
      '(menu-item "Скрыть этот буфер из вкладок" vtabs-exclude-tab
                  :help "Добавить буфер в список исключений без закрытия"))
    (define-key-after menu [sep-2] '(menu-item "--"))
    (define-key-after menu [settings]
      `(menu-item "Настройки вкладок" ,(vtabs--build-settings-menu)))
    (popup-menu menu event)))

;;;; Keymaps

(defvar-keymap vtabs-tab-map
  :doc "Keymap for `vtabs' tab body."
  "<tab-line> <down-mouse-1>"      #'tab-line-select-tab
  "<tab-line> <mouse-2>"           #'vtabs-close-tab
  "<tab-line> <down-mouse-3>"      #'vtabs-tab-context-menu
  "<tab-line> <touchscreen-begin>" #'tab-line-select-tab
  "RET" #'tab-line-select-tab)

(defvar-keymap vtabs-close-map
  :doc "Keymap for `vtabs' close / modified button."
  "<tab-line> <down-mouse-1>"      #'ignore
  "<tab-line> <mouse-1>"           #'vtabs-close-tab
  "<tab-line> <mouse-2>"           #'vtabs-close-tab
  "<tab-line> <down-mouse-3>"      #'vtabs-tab-context-menu
  "<tab-line> <touchscreen-begin>" #'vtabs-close-tab)

(defvar-keymap vtabs-mode-map
  :doc "Global keymap for `vtabs-mode'."
  "C-<tab>"         #'vtabs-next-tab
  "C-S-<tab>"       #'vtabs-prev-tab
  "C-<iso-lefttab>" #'vtabs-prev-tab
  "C-S-<iso-lefttab>" #'vtabs-prev-tab)

;;;; Mode Setup & Teardown

(defvar vtabs--saved-state nil
  "Saved `tab-line' settings restored when `vtabs-mode' is disabled.")

(defun vtabs--apply-faces ()
  "Apply current `vtabs-theme' palette to `vtabs' and `tab-line' faces."
  (let ((p (vtabs--palette)))
    (when (find-font (font-spec :family "Adwaita Sans"))
      (set-face-attribute 'vtabs-bar nil :family "Adwaita Sans"))
    (set-face-attribute 'vtabs-bar nil
                        :background (plist-get p :strip)
                        :foreground (plist-get p :inactive-fg))
    (set-face-attribute 'vtabs-active nil
                        :background (plist-get p :active-bg)
                        :foreground (plist-get p :active-fg))
    (set-face-attribute 'vtabs-active-inactive-window nil
                        :background (plist-get p :active-bg)
                        :foreground (plist-get p :active-dim-fg))
    (set-face-attribute 'vtabs-inactive nil
                        :background (plist-get p :inactive-bg)
                        :foreground (plist-get p :inactive-fg))
    (set-face-attribute 'vtabs-hover nil
                        :background (plist-get p :hover-bg)
                        :foreground (plist-get p :active-fg))
    (set-face-attribute 'vtabs-active-hover nil
                        :background (plist-get p :active-bg)
                        :foreground (plist-get p :active-fg))
    (set-face-attribute 'vtabs-close-active nil
                        :background (plist-get p :active-bg)
                        :foreground (plist-get p :close-fg))
    (set-face-attribute 'vtabs-close-inactive nil
                        :background (plist-get p :inactive-bg)
                        :foreground (plist-get p :close-inactive-fg))
    (set-face-attribute 'vtabs-close-hover nil
                        :background (plist-get p :close-hover-bg)
                        :foreground (plist-get p :close-hover-fg))
    (set-face-attribute 'vtabs-modified-active nil
                        :background (plist-get p :active-bg)
                        :foreground (plist-get p :modified-fg))
    (set-face-attribute 'vtabs-modified-inactive nil
                        :background (plist-get p :inactive-bg)
                        :foreground (plist-get p :modified-fg))
    (set-face-attribute 'vtabs-path-active nil
                        :background (plist-get p :active-bg)
                        :foreground (plist-get p :path-fg))
    (set-face-attribute 'vtabs-path-inactive nil
                        :background (plist-get p :inactive-bg)
                        :foreground (plist-get p :path-fg))
    (set-face-attribute 'vtabs-separator nil
                        :background (plist-get p :strip)
                        :foreground (plist-get p :strip))
    (set-face-attribute 'vtabs-button nil
                        :background (plist-get p :strip)
                        :foreground (plist-get p :inactive-fg))
    (set-face-attribute 'vtabs-button-hover nil
                        :background (plist-get p :hover-bg)
                        :foreground (plist-get p :active-fg))
    (set-face-attribute 'tab-line nil
                        :inherit 'vtabs-bar
                        :background (plist-get p :strip)
                        :foreground (plist-get p :inactive-fg)
                        :box nil :underline nil :overline nil)
    (set-face-attribute 'tab-line-tab nil
                        :inherit 'vtabs-inactive
                        :box nil :underline nil :overline nil)
    (set-face-attribute 'tab-line-tab-inactive nil
                        :inherit 'vtabs-inactive
                        :box nil :underline nil :overline nil)
    (set-face-attribute 'tab-line-tab-current nil
                        :inherit 'vtabs-active
                        :box nil :underline nil :overline nil)
    (set-face-attribute 'tab-line-highlight nil
                        :inherit 'vtabs-hover
                        :box nil :underline nil :overline nil)))

(defvar tab-line-tabs-window-buffers-filter-function)

(defun vtabs--apply-settings ()
  "Configure `tab-line' variables and faces for `vtabs'."
  (setq tab-line-tabs-function #'tab-line-tabs-fixed-window-buffers
        tab-line-tab-name-format-function #'vtabs--format-tab
        tab-line-cache-key-function #'vtabs--cache-key
        tab-line-separator (vtabs--divider-string)
        tab-line-new-button-show vtabs-show-new-button
        tab-line-new-tab-choice #'vtabs-new-tab
        tab-line-new-button (propertize (concat " " (vtabs--ui-glyph 'new) " ")
                                        'face 'vtabs-button
                                        'mouse-face 'vtabs-button-hover
                                        'keymap tab-line-add-map
                                        'pointer 'hand
                                        'help-echo "Открыть файл в новой вкладке")
        tab-line-left-button (propertize (concat " " (vtabs--ui-glyph 'left) " ")
                                         'face 'vtabs-button
                                         'mouse-face 'vtabs-button-hover
                                         'keymap tab-line-left-map
                                         'pointer 'hand
                                         'help-echo "Прокрутить вкладки влево")
        tab-line-right-button (propertize (concat " " (vtabs--ui-glyph 'right) " ")
                                          'face 'vtabs-button
                                          'mouse-face 'vtabs-button-hover
                                          'keymap tab-line-right-map
                                          'pointer 'hand
                                          'help-echo "Прокрутить вкладки вправо")
        tab-line-close-tab-function #'kill-buffer)
  (when (boundp 'tab-line-tabs-window-buffers-filter-function)
    (setq tab-line-tabs-window-buffers-filter-function #'vtabs--filter-buffers))
  (vtabs--apply-faces))

(defun vtabs--after-make-frame (frame)
  "Refresh `vtabs' SVG cache and faces when a new FRAME is created."
  (when (and vtabs-mode (display-graphic-p frame))
    (with-selected-frame frame
      (clrhash vtabs--svg-cache)
      (vtabs--apply-settings)
      (vtabs--force-update t))))

;;;###autoload
(define-minor-mode vtabs-mode
  "Toggle VS Code style buffer tabs in all windows."
  :global t
  :keymap vtabs-mode-map
  :group 'vtabs
  (if vtabs-mode
      (progn
        (setq vtabs--saved-state
              (list :global-tab-line global-tab-line-mode
                    :tabs-fn tab-line-tabs-function
                    :filter-fn (when (boundp 'tab-line-tabs-window-buffers-filter-function)
                                 tab-line-tabs-window-buffers-filter-function)
                    :format-fn tab-line-tab-name-format-function
                    :cache-fn tab-line-cache-key-function
                    :separator tab-line-separator
                    :new-show tab-line-new-button-show
                    :new-choice tab-line-new-tab-choice
                    :new-btn tab-line-new-button
                    :left-btn tab-line-left-button
                    :right-btn tab-line-right-button
                    :close-fn tab-line-close-tab-function))
        (vtabs--apply-settings)
        (unless (boundp 'tab-line-tabs-window-buffers-filter-function)
          (advice-add 'tab-line-tabs-window-buffers :filter-return #'vtabs--filter-buffers))
        (advice-add 'tab-line-format :around #'vtabs--format-guard)
        (global-tab-line-mode 1)
        (add-hook 'after-make-frame-functions #'vtabs--after-make-frame)
        (vtabs--force-update t))
    (remove-hook 'after-make-frame-functions #'vtabs--after-make-frame)
    (advice-remove 'tab-line-format #'vtabs--format-guard)
    (advice-remove 'tab-line-tabs-window-buffers #'vtabs--filter-buffers)
    (when vtabs--saved-state
      (setq tab-line-tabs-function (plist-get vtabs--saved-state :tabs-fn)
            tab-line-tab-name-format-function (plist-get vtabs--saved-state :format-fn)
            tab-line-cache-key-function (plist-get vtabs--saved-state :cache-fn)
            tab-line-separator (plist-get vtabs--saved-state :separator)
            tab-line-new-button-show (plist-get vtabs--saved-state :new-show)
            tab-line-new-tab-choice (plist-get vtabs--saved-state :new-choice)
            tab-line-new-button (plist-get vtabs--saved-state :new-btn)
            tab-line-left-button (plist-get vtabs--saved-state :left-btn)
            tab-line-right-button (plist-get vtabs--saved-state :right-btn)
            tab-line-close-tab-function (plist-get vtabs--saved-state :close-fn))
      (when (boundp 'tab-line-tabs-window-buffers-filter-function)
        (setq tab-line-tabs-window-buffers-filter-function
              (plist-get vtabs--saved-state :filter-fn)))
      (unless (plist-get vtabs--saved-state :global-tab-line)
        (global-tab-line-mode -1))
      (setq vtabs--saved-state nil))
    (vtabs--force-update t)))

(provide 'VTabs)
;;; VTabs.el ends here
