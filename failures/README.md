# Failure catalog

Failures we break on purpose to test the self-healing agent.

| # | Name | What is broken | Expected fix |
|---|------|----------------|--------------|
| 1 | compile-error | Missing semicolon in a C file | Add the semicolon |
| 2 | link-error | Call to a function that is never defined | Add or fix the definition |
| 3 | include-case | `#include "Utils.h"` but the file is `utils.h` | Fix the letter case |
| 4 | unit-test-fail | A test expects the wrong value | Fix the code or the test |
| 5 | workflow-yaml | Wrong indentation in a workflow file | Fix the YAML |
| 6 | ppc-crash | Little-endian read that crashes on PowerPC | Use big-endian reading |
