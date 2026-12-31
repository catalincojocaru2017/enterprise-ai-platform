# ADR 0009: no keys, two accounts, and a second plan

**Status:** accepted, December 2026

**Decision.**
1. GitHub signs in with workload identity federation. No service account key exists anywhere.
2. Pull requests use an account that can only read. Applying needs a protected environment and another account.
3. A saved plan is never uploaded. The apply job plans again and continues only if the fingerprint equals the approved one.
4. A check stops deletes of data, public access, wide roles and keys. An exception names one exact address.

**Why plan twice?** A saved plan is the usual advice. But it contains values in clear text, and in a public repository anyone can download workflow artifacts. Comparing fingerprints gives the same promise without the file.

**Consequences.** If something changes between review and apply, the job stops and somebody looks again. That is annoying, and correct.

**Known gap.** A read-only account still reads a lot. Pull requests from forks therefore get no cloud access at all, and only people with write access can start a plan.
