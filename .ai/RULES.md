# Global Development Rules

## 1. Correctness First

- Correctness takes priority over code elegance and theoretical generality.
- Prefer simple and maintainable implementations.
- Do not introduce unnecessary abstractions or complexity.
- Do not solve hypothetical problems without a concrete requirement.
- Do not add defensive checks without a clear protection purpose.
- Avoid repeating validations already guaranteed by the caller or function contract.
- Prefer explicit function contracts over excessive runtime checks.
- Do not silently convert invalid inputs into default values unless specified by the API.
- Preserve meaningful validation at public API boundaries.
- Do not optimize for the number of checks or lines of code.

## 2. Minimal Changes

- Modify only files relevant to the requested task.
- Preserve existing behavior unless a behavior change is explicitly requested.
- Do not perform unrelated refactoring.
- Do not rename, reorganize, or remove existing functions without approval.

## 3. API Stability

- Treat existing public APIs as stable.
- Do not change function signatures, argument semantics, return values, or error behavior without approval.
- New functionality should remain backward compatible whenever practical.

## 4. Dependency Management

- Do not introduce new dependencies without approval.
- Prefer existing project dependencies and core Perl modules.

## 5. Scope Control

Classify findings into:

- P0: Confirmed bugs or serious correctness problems.
- P1: API incompatibilities, incorrect documentation, or essential missing tests.
- P2: Optional maintainability or readability improvements.
- P3: Style preferences or speculative edge cases.

Only P0 and P1 findings should normally block task completion.

Do not repeatedly expand the scope of a completed task.

## 6. Instruction Maintenance

- Do not modify `.ai/` automatically during normal development.
- Do not turn individual review findings into permanent rules.
- New rules require explicit user approval.
- Prefer updating existing instructions over creating new files.
