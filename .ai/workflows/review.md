# Code Review Workflow

## 1. Review Scope

Review only the requested files, functions, and their directly relevant dependencies.

Do not modify any files during review.

Do not expand the review scope into unrelated modules or functionality.

## 2. Code Understanding

Before identifying problems, understand the actual implementation.

For each relevant function, examine:

- Its purpose and responsibilities.
- Input arguments and expected input conditions.
- Return values and observable behavior.
- Internal processing logic.
- Execution flow and important branches.
- Dependencies and interactions with other functions.
- Side effects and error handling.

Summarize the function's actual behavior based on the implementation.

Do not infer intended behavior solely from function names or comments.

When necessary, inspect callers and callees to understand how data flows through the code.

## 3. Logic and Functionality Analysis

Evaluate whether the implementation correctly performs its intended responsibilities.

Pay attention to:

- Incorrect conditions or branch logic.
- Incorrect data transformations.
- Missing or incorrect processing steps.
- Unexpected interactions between functions.
- Incorrect handling of supported inputs.
- Inconsistent return values or side effects.
- Error handling that changes or obscures expected behavior.

Distinguish between confirmed defects and behavior that requires clarification.

Do not assume undocumented functionality is required.

## 4. Code Quality Analysis

Evaluate whether the implementation is unnecessarily complicated or defensive.

Pay attention to:

- Repeated or redundant validation.
- Unnecessary type checks and defensive conditions.
- Unnecessary fallback logic and default values.
- Redundant branches or duplicated processing.
- Unnecessary abstractions and helper functions.
- Excessive error handling.
- Code that obscures the actual processing logic.

For each potential issue, explain its actual cost or disadvantage.

Do not recommend removing checks merely to reduce code length.

Preserve validation that protects public API boundaries or meaningful runtime assumptions.

## 5. Finding Classification

Classify findings into:

- P0: Confirmed critical correctness bugs.
- P1: Confirmed functional defects, API incompatibilities, or incorrect documentation.
- P2: Optional maintainability, complexity, or testing improvements.
- P3: Subjective style preferences or speculative concerns.

Only confirmed issues should be classified as P0 or P1.

Do not classify theoretical edge cases or personal preferences as defects.

## 6. Reporting

Organize the review report into the following sections:

### A. Implementation Summary

Describe:

- The purpose of the reviewed functionality.
- The responsibilities of relevant functions.
- The main execution flow.
- Important dependencies and interactions.

### B. Findings

For each finding, provide:

- Priority.
- File and function location.
- Current implementation behavior.
- Problem description.
- Technical justification.
- Possible impact.
- Suggested correction.

If no issues are found, explicitly state that.

### C. Optional Improvements

List P2 and P3 suggestions separately from confirmed defects.

Explain the expected benefit and potential trade-offs.

Do not present optional improvements as required modifications.

### D. Overall Assessment

Summarize:

- Whether the implementation is functionally correct.
- Whether its logic is clear and reasonably structured.
- Whether unnecessary complexity or defensive code exists.
- Whether any issues require further clarification.

## 7. Review Restrictions

- Do not modify source code, tests, or POD.
- Do not perform refactoring during review.
- Do not invent requirements or unsupported input scenarios.
- Do not recommend changes solely based on personal coding preferences.
- Do not repeatedly report the same issue in different forms.
- Do not introduce new findings unrelated to the original review scope.
- Do not turn optional improvements into mandatory changes.

## 8. Completion Criteria

The review is complete when:

- The relevant implementation and execution flow have been understood.
- The requested functionality has been analyzed.
- Confirmed defects and optional improvements have been distinguished.
- All findings within the agreed scope have been reported.

After completing the review, stop and wait for further instructions.

Do not automatically start fixing issues or expanding the review scope.
