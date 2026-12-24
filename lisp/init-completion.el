;;; init-completion.el --- Built-in Emacs 31 completion and search -*- lexical-binding: t; -*-

;;; Commentary:

;; Pure built-in completion powered by Emacs 31's enhanced *Completions*
;; buffer: live narrowing (`completion-eager-update' / `completion-eager-display'),
;; single-column annotated candidates, and direct minibuffer navigation
;; with `C-n' / `C-p'.  TAB indents first, then triggers in-buffer
;; completion via the same built-in UI.  Completion Preview stays off.

;;; Code:

(setq completion-ignore-case t
      read-file-name-completion-ignore-case t
      read-buffer-completion-ignore-case t
      text-mode-ispell-word-completion nil
      tab-always-indent 'complete)

;;;; Minibuffer and *Completions* (Emacs 31)

(use-package minibuffer
  :ensure nil
  :bind (:map minibuffer-visible-completions-up-down-map
              ("C-n" . minibuffer-next-completion)
              ("C-p" . minibuffer-previous-completion))
  :custom
  ;; Live-updating single-column *Completions* buffer.
  (completion-auto-help t)
  (completion-auto-select 'second-tab)
  (completion-eager-display t)             ; Emacs 31: open automatically.
  (completion-eager-update t)              ; Emacs 31: narrow as you type.
  (minibuffer-visible-completions 'up-down) ; Emacs 31: keep C-b/C-f in prompt.
  (completion-show-help nil)
  (completions-format 'one-column)
  (completions-max-height 10)
  (completions-detailed t)
  (completions-header-format nil)
  (completions-sort 'historical)
  ;; Built-in flexible matching without Orderless.
  (completion-styles '(basic partial-completion substring flex))
  (completion-category-defaults nil)
  (completion-category-overrides
   '((file (styles basic partial-completion))
     (eglot-capf (styles basic substring))))
  (completion-pcm-leading-wildcard t))     ; Emacs 31: substring file matching.

;;;; Built-in navigation and search (replacing Consult)

(use-package emacs
  :ensure nil
  :bind (([remap yank-pop] . yank-from-kill-ring)
         ("M-g l" . occur)
         ("C-c s" . project-find-regexp)))

(provide 'init-completion)
;;; init-completion.el ends here
