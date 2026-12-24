;;; init-ui.el --- Appearance -*- lexical-binding: t; -*-

;;; Commentary:

;; Theme, fonts, mode line, cursor, parentheses and scrolling.

;;; Code:

;;;; Theme

(use-package tau-gruvbox-theme
  :ensure nil
  :no-require t
  :demand t
  :init
  (add-to-list 'custom-theme-load-path (locate-user-emacs-file "site-lisp/"))
  :config
  (let* ((source (locate-user-emacs-file "site-lisp/tau-gruvbox-theme.el"))
         (load-prefer-newer t))
    (when (and (not noninteractive)
               (file-newer-than-file-p source (concat source "c"))
               (file-writable-p (file-name-directory source)))
      (condition-case err
          (byte-compile-file source)
        (file-error (message "Using theme source: %s" (error-message-string err)))))
    (load-theme 'tau-gruvbox t)))

;;;; Fonts

(declare-function set-fontset-font "fontset.c"
                  (fontset characters font-spec &optional frame add))

(defvar tau-font-families '("IosevkaTerm NFM" "Ioskeley Mono" "monospace")
  "Default font candidates, in order of preference.")

(defvar tau-font-height 150
  "Height of the default face, in 1/10 pt.")

(defvar tau-cjk-font-families '("LXGW WenKai Mono")
  "CJK font candidates, in order of preference.")

(defvar tau-emoji-font-families
  '("Noto Color Emoji" "Apple Color Emoji" "Segoe UI Emoji")
  "Emoji font candidates, in order of preference.")

(defun tau--first-font (families)
  "Return the first font family in FAMILIES that is installed."
  (catch 'found
    (dolist (family families)
      (when (find-font (font-spec :family family))
        (throw 'found family)))))

(defun tau-setup-fonts ()
  "Set up fonts on a graphical display.
Return non-nil if the display is graphical."
  (when (display-graphic-p)
    (when-let* ((family (tau--first-font tau-font-families)))
      (set-face-attribute 'default nil :family family :height tau-font-height)
      (set-face-attribute 'fixed-pitch nil :family family :height 1.0))
    (when-let* ((family (tau--first-font tau-cjk-font-families)))
      (dolist (charset '(han cjk-misc kana bopomofo))
        (set-fontset-font t charset (font-spec :family family))))
    (when-let* ((family (tau--first-font tau-emoji-font-families)))
      (set-fontset-font t 'emoji (font-spec :family family) nil 'prepend))
    t))

(defun tau--setup-fonts-in-first-gui-frame ()
  "Set up fonts once the daemon creates its first graphical frame."
  (when (tau-setup-fonts)
    (remove-hook 'server-after-make-frame-hook
                 #'tau--setup-fonts-in-first-gui-frame)))

(if (daemonp)
    (add-hook 'server-after-make-frame-hook #'tau--setup-fonts-in-first-gui-frame)
  (tau-setup-fonts))

;;;; Mode line

;; Emacs 31: fold minor-mode lighters into a single button.
(setq mode-line-collapse-minor-modes t)

;;;; Cursor

(blink-cursor-mode -1)

(setq visible-cursor nil
      xterm-update-cursor t)               ; Emacs 31: cursor shape on TTYs.

;;;; Parentheses

;; `show-paren-mode' is on by default.
(setq show-paren-delay 0
      show-paren-context-when-offscreen 'overlay)

;;;; Scrolling

(setq scroll-margin 0
      scroll-conservatively 101
      scroll-preserve-screen-position t
      auto-window-vscroll nil)

(add-hook 'tau-first-input-hook
          (lambda ()
            (when (or (display-graphic-p) (daemonp))
              (pixel-scroll-precision-mode 1))))

;;;; Terminal

(unless (display-graphic-p)
  ;; The menu bar of the initial terminal frame is created before
  ;; early-init.el can disable it.
  (menu-bar-mode -1)
  ;; Emacs 31: show tooltips in terminal child frames.
  (when (fboundp 'tty-tip-mode)
    (tty-tip-mode 1)))

(provide 'init-ui)
;;; init-ui.el ends here
