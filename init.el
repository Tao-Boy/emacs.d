;;; init.el --- Main configuration entry point -*- lexical-binding: t; -*-

;;; Commentary:

;; Loads the modules under `lisp/' in dependency order.  Each module is
;; a plain feature (`init-*'), so a single module can be reloaded with
;; `M-x load-library'.  See README.md for the layout and for the
;; startup performance techniques in use.

;;; Code:

(when (version< emacs-version "31.1")
  (display-warning 'init (format "This configuration targets Emacs 31.1; \
running %s, some features will be missing or broken." emacs-version)))

;;;; Load path

(add-to-list 'load-path (locate-user-emacs-file "lisp/"))
(add-to-list 'load-path (locate-user-emacs-file "site-lisp/"))

;;;; Modules

(require 'init-const)
(require 'init-package)      ; Mirrors, package.el + use-package
(require 'init-basic)        ; Better defaults, GC policy, session state
(require 'init-ui)           ; Theme, fonts, mode line, scrolling
(require 'init-keybindings)  ; Native Emacs bindings
(require 'init-completion)   ; Built-in Emacs 31 completion and search
(require 'init-snippet)      ; Auto-activating LaTeX math snippets
(require 'init-dired)        ; Dired, Dired-X
(require 'init-prog)         ; Tree-sitter, Eglot, Flymake, Hideshow, Project
(require 'init-org)          ; Org, capture and agenda

;;;; Customize

;; Loaded last so that settings saved through Customize win.
(setq custom-file (locate-user-emacs-file "custom.el"))
(load custom-file 'noerror 'nomessage)

;;;; Startup report

(add-hook 'emacs-startup-hook
          (lambda ()
            (message "Emacs ready in %s with %d garbage collections."
                     (emacs-init-time "%.3fs") gcs-done)))

;;; init.el ends here
