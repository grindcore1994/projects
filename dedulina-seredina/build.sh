#!/bin/sh
set -e
cd "$(dirname "$0")"
./node_modules/.bin/esbuild main.js --bundle --minify --target=es2020 --outfile=dist/toy.js --legal-comments=none
