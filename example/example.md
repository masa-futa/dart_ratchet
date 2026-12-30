# Example

`lib/shipping.dart` already has a function that is more complex than you would like.

```dart
int shippingFee(String country, int grams, {bool express = false}) {
  if (country == 'JP') {
    if (express) {
      return grams > 1000 ? 1500 : 900;
    }
    return grams > 1000 ? 800 : 500;
  }
  return grams > 1000 ? 4000 : 2500;
}
```

`quality.yaml` sets the limit. It is low here to keep the example short; the default is 15.

```yaml
metrics:
  cyclomatic-complexity:
    threshold: 5
```

Record the existing violation, and the check passes.

```console
$ dart_ratchet baseline
Recorded 1 entry in quality_baseline.json (1 added or loosened, 0 improved or resolved, 0 now excluded)

$ dart_ratchet check
Passed: 0 errors, 0 warnings, 1 existing violation
Measured 1 file (0 excluded) / Disabled metrics: ignore-comment, lcom4, circular-dependency / Suppression comments: 0 (0 measurements suppressed)
```

Then someone adds `if (country == 'US' && express) return 6000;` before the last line. The function got worse, so the check fails with exit code 1.

```console
$ dart_ratchet check
error lib/shipping.dart:1 shippingFee: Cyclomatic complexity 8, limit 5, reference 6 [cyclomatic-complexity]

Failed: 1 error, 0 warnings, 0 existing violations
Measured 1 file (0 excluded) / Disabled metrics: ignore-comment, lcom4, circular-dependency / Suppression comments: 0 (0 measurements suppressed)
```

To run this on pull requests, see [the GitHub Action](https://github.com/masa-futa/dart_ratchet#github-action).
