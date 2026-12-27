# Bug Fix Workflow

1. Reproduce or identify the reported problem.
2. Inspect the relevant implementation and call paths.
3. Determine the root cause.
4. Check whether the behavior violates an existing API contract.
5. Implement the smallest correct fix.
6. Add a regression test.
7. Run relevant tests.

Do not rewrite the surrounding implementation unless necessary to fix the bug.

If the problem cannot be reproduced or confirmed, report the uncertainty instead of making speculative changes.
