;;; init-prog.el --- Programming -*- lexical-binding: t; -*-

;;; Commentary:

;; Common `prog-mode' setup, Emacs 31 tree-sitter major modes,
;; Hideshow folding, Eglot, Flymake, Project, Xref and Grep.

;;; Code:

;;;; prog-mode

(use-package display-line-numbers
  :hook (prog-mode . display-line-numbers-mode)
  ;; Absolute numbers, for `M-g g'.
  :custom (display-line-numbers-type t))

(add-hook 'prog-mode-hook #'electric-pair-local-mode)

;; Emacs 31: built-in folding with edge indicators and hidden line counts.
(use-package hideshow
  :hook (prog-mode . hs-minor-mode)
  :custom
  (hs-show-indicators t)
  (hs-display-lines-hidden t))

;;;; Tree-sitter

(defvar tau-github-mirror)
(defvar treesit-major-mode-remap-alist)
(declare-function treesit-parser-list "treesit.c" (&optional buffer language tag))

(defun tau--call-with-github-mirror (fn &rest args)
  "Call FN with ARGS while git fetches GitHub through `tau-github-mirror'.
The URL rewrite (`tau-github-mirror' is defined in `init-package') is
passed to git through its environment (git 2.31+), so the pinned
grammar recipes that Emacs 31 ships are kept as is and no global git
configuration is touched."
  (if (not tau-github-mirror)
      (apply fn args)
    (let* ((n (string-to-number (or (getenv "GIT_CONFIG_COUNT") "0")))
           (process-environment
            (append (list (format "GIT_CONFIG_COUNT=%d" (1+ n))
                          (format "GIT_CONFIG_KEY_%d=url.%s.insteadOf"
                                  n tau-github-mirror)
                          (format "GIT_CONFIG_VALUE_%d=https://github.com/" n))
                    process-environment)))
      (apply fn args))))

;; Emacs 31: the built-in tree-sitter modes register themselves in
;; `treesit-major-mode-remap-alist', together with grammar recipes
;; pinned to versions they are known to work with.  Opening a file in
;; one of these modes offers to install a missing grammar
;; (`treesit-auto-install-grammar' is `ask' by default).
(setq treesit-enabled-modes '(python-ts-mode
                              c-ts-mode c++-ts-mode c-or-c++-ts-mode
                              bash-ts-mode
                              rust-ts-mode
                              lua-ts-mode
                              cmake-ts-mode
                              json-ts-mode
                              yaml-ts-mode
                              toml-ts-mode))

(defun tau--treesit-fallback ()
  "Switch to the classic major mode if the tree-sitter mode did not start.
That happens when the grammar is missing (its installation was declined
or failed) or the buffer is too large for tree-sitter."
  (unless (treesit-parser-list)
    (let ((classic (car (rassq major-mode treesit-major-mode-remap-alist))))
      (when (and classic (fboundp classic))
        (funcall classic)))))

;; Some Emacs builds omit the remap table and parser functions entirely.
(when (and (boundp 'treesit-major-mode-remap-alist)
           (treesit-available-p))
  (advice-add 'treesit-install-language-grammar
              :around #'tau--call-with-github-mirror)
  (dolist (remap treesit-major-mode-remap-alist)
    (when (memq (cdr remap) treesit-enabled-modes)
      (add-to-list 'major-mode-remap-alist remap)
      (add-hook (intern (format "%s-hook" (cdr remap))) #'tau--treesit-fallback))))

;;;; Eglot & Flymake

(use-package eglot
  :defer t
  :custom
  (eglot-autoshutdown t)                    ; Stop servers with their last buffer.
  (eglot-events-buffer-config '(:size 0)))  ; Logging every message is slow.

(use-package flymake
  :defer t
  :bind (:map flymake-mode-map
              ("M-g d" . flymake-show-buffer-diagnostics))
  :custom
  (flymake-show-diagnostics-at-end-of-line 'short))

;;;; Project, Xref and Grep

(use-package project
  :defer t
  :custom
  (project-vc-extra-root-markers '(".project" "pyproject.toml"
                                   "Cargo.toml" "CMakeLists.txt")))

(use-package xref
  :defer t
  :config
  (setq xref-search-program (if (executable-find "rg") 'ripgrep 'grep)))

(use-package grep
  :defer t
  :custom
  (grep-use-headings t))

(provide 'init-prog)
;;; init-prog.el ends here
