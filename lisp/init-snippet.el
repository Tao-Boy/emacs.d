;;; init-snippet.el --- Auto-activating LaTeX math snippets -*- lexical-binding: t; -*-

;;; Commentary:

;; Zero-dependency local `tau-math-aas-mode' (inspired by `aas.el' /
;; `laas.el') replacing `cdlatex' in Org and LaTeX buffers.

;;; Code:

(use-package tau-math-aas
  :ensure nil
  :hook ((org-mode latex-mode LaTeX-mode) . tau-math-aas-mode))

(provide 'init-snippet)
;;; init-snippet.el ends here
