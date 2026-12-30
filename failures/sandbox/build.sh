#!/bin/sh
set -e
cd "$(dirname "$0")"
gcc -Wall -Werror -o app src/main.c src/utils.c
gcc -Wall -Werror -o test_utils tests/test_utils.c src/utils.c
./test_utils
./app
