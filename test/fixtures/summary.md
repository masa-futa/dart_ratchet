<!-- dart_ratchet:summary -->
## ❌ Quality check: 1 fix required

| Check | Result | Details |
| --- | --- | --- |
| dart analyze | ❌ | 2 errors, 3 warnings |
| Tests | ❌ | 4 failed, 3 passed, 1 skipped |
| Dependency rules | ✅ | No violations |
| Quality metrics | ❌ | 1 regression, 1 warning |

### Must fix

| Location | Metric | Before → After | Limit |
| --- | --- | --- | --- |
| `lib/cart_notifier.dart:42` `CartNotifier.applyCoupon` | Cyclomatic complexity | 12 → 18 | 15 |

### Worth checking

- `lib/order_repository.dart`: Null assertions (`!`) increased by 2 (1 → 3)

### Issues from dart analyze

- Error `lib/a.dart:2` `return_of_invalid_type`: `A value of type 'String' can't be returned from the function 'f' because it has a return type of 'int'.`
- Error `test/broken_test.dart:1` `invalid_assignment`: `A value of type 'String' can't be assigned to a variable of type 'int'.`
- Warning `lib/a.dart:1` `unused_import`: `Unused import: 'dart:io'.`
- Warning `lib/a.dart:4` `dead_code`: `Dead code.`
- Warning `test/broken_test.dart:1` `unused_local_variable`: `The value of the local variable 'x' isn't used.`

### Failed tests

- `test/a_test.dart:7` `` fails | `x` ``: `Expected: <2> Actual: <1>`
- `test/a_test.dart:8` `throws`: `Bad state: x`
- `test/a_test.dart:11` `late`: `late`
- `test/broken_test.dart` `loading test/broken_test.dart`: `Failed to load "test/broken_test.dart": test/broken_test.dart:1:23: Error: A value of type 'String' can't be assigned to a variable of type 'int'. void main() { int x = "a"; } ^`

Disabled metrics: `lcom4` / Suppression comments: 1
