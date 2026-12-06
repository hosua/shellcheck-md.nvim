# Code

### Problematic code:

```sh
echo $1
for i in $*; do :; done
```

### Correct code:

```sh
echo "$1"
for i in "$@"; do :; done
```

Inline `$var` and a path `/usr/bin/env`.
