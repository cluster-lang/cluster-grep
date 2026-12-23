# cluster-grep Examples

Run these from the repository root:

```bash
# 1. Search all Cluster functions with language type filter
./bin/cluster-grep -t cl "^fn \w+" examples/

# 2. Multi-pattern search from file with smart-case
./bin/cluster-grep -S -f examples/patterns.txt examples/

# 3. Extract timestamps from server.log using counted quantifiers
./bin/cluster-grep -o "\d{4}-\d{2}-\d{2}" examples/server.log

# 4. Lazy quantifier extraction + JSONL output with stats
./bin/cluster-grep -o "<.+?>" examples/server.log
./bin/cluster-grep --json --stats "ERROR" examples/server.log

# 5. Search-and-replace preview ($0 = full match)
./bin/cluster-grep -r "[$0]" "ERROR|WARN" examples/server.log
```
