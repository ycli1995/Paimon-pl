# Testing Rules

- Use the existing test framework and project conventions.
- Organize subtests by test scenario: do not force all cases belonging to the same function or method into a single subtest; split them into scenario-based subtests.
- Add tests for new public behavior.
- Add regression tests for confirmed bugs.
- Test important boundary conditions defined by the function contract.
- Do not add tests for arbitrary hypothetical behavior without a requirement.
- Ensure existing tests continue to pass after modifications.
- Do not weaken or remove existing tests merely to make implementation pass.