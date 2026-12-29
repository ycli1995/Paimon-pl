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

## 7. Function Reuse

Before implementing new functionality, inspect the existing codebase for functions that already provide the required behavior.

- Prefer reusing existing project functions over writing new implementations of the same or similar functionality.
- Search for existing functions by purpose and behavior, not only by function name.
- Check relevant modules, utilities, parent classes, and existing dependencies before introducing a new helper.
- Do not create temporary, local, anonymous, or private helper functions when an existing function can reasonably handle the task.
- Do not duplicate validation, conversion, path handling, error handling, or other common operations already implemented by existing functions.
- If an existing function can be reasonably extended without breaking its existing contract, consider extending it instead of creating another function.
- Do not modify an existing function's public behavior or API solely to accommodate a new use case without approval.
- Do not force reuse when the existing function has a different responsibility, incompatible semantics, or would become unnecessarily complex.

Before introducing a new reusable function, explain why existing functions cannot adequately fulfill the requirement.

Prefer a single, well-maintained implementation over multiple similar implementations.

### Partial Function Reuse

When an existing function only partially satisfies a requirement:

- Reuse the existing function for the behavior it already supports.
- Implement only the missing behavior with additional logic or a new helper function.
- Do not reimplement the entire operation merely because the existing function cannot fulfill the complete requirement.
- Keep new logic focused on the functionality that is genuinely missing.
- Preserve the existing function's behavior and contract.
- Avoid duplicating functionality already provided by the existing function, even when additional processing is required afterward.

Prefer composing existing functions with minimal additional logic over replacing them with a new implementation.

Do not introduce a new helper function if a small amount of additional logic in the existing workflow is sufficient.

