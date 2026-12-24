;;; init-package.el --- package.el and use-package -*- lexical-binding: t; -*-

;;; Code:

(setq use-package-always-ensure nil
      package-check-signature nil
      use-package-compute-statistics init-file-debug
      use-package-enable-imenu-support t)

(require 'use-package)

(defvar tau-elpa-mirror "https://mirrors.ustc.edu.cn/elpa/"
  "URL under which the gnu, gnu-devel, nongnu and melpa archives are mirrored.")

(defvar tau-github-mirror "https://gh-proxy.com/github.com/"
  "URL prefix replacing https://github.com/ for tree-sitter downloads.")

(use-package package
  :custom
  (package-archives
   (mapcar (lambda (archive)
             (cons archive (concat tau-elpa-mirror archive "/")))
           '("gnu" "gnu-devel" "nongnu" "melpa")))
  ;; Keep `gnu-devel' at priority 0 so only explicitly pinned packages (org)
  ;; are pulled from development snapshots.
  (package-archive-priorities
   '(("gnu" . 3) ("melpa" . 2) ("nongnu" . 1) ("gnu-devel" . 0)))
  ;; Pin Org here directly instead of `:pin' in `use-package', which triggers
  ;; an unnecessary `package-initialize' warning during init.
  (package-pinned-packages '((org . "gnu-devel")))
  ;; Keep package.el's default signature checking.  Use M-x package-upgrade
  ;; RET org RET to opt into the pinned preview engine, then restart.
  :hook (package-menu-mode . hl-line-mode))

(provide 'init-package)
;;; init-package.el ends here
