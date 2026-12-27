# API Design Rules

## Function Interface

For each public function, keep the following behavior clear:

- Required and optional arguments.
- Accepted argument types.
- Default values.
- Return value and return context.
- Error conditions.

## Compatibility

- Preserve existing argument semantics.
- Preserve scalar and list context behavior where applicable.
- Do not silently change default values.
- Do not change return types or error behavior without approval.

## Validation

- Validate inputs when required by the function contract.
- Distinguish undefined values from invalid values.
- Avoid redundant validation when the caller and function contract already guarantee the input.

## Naming

- Follow existing function and argument naming conventions.
- Avoid introducing aliases unless there is a clear compatibility or usability reason.