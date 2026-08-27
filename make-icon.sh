#!/bin/zsh

set -euo pipefail
cd "${0:A:h}"

swift Tools/render-html-icon.swift
swift Tools/make-icon.swift
