# Perl Coding Rules

## General

- Follow the existing coding style of the project.
- Use strict and warnings where appropriate.
- Prefer readable and explicit code over overly compact expressions.
- Avoid unnecessary global variables and implicit side effects.

## Undefined and Boolean Values

- Distinguish `undef`, empty strings, zero, and false values correctly.
- Do not use truthiness checks when testing whether a string is empty.
- The string `"0"` must not be treated as an empty string.
- Use `defined` when checking whether a value is defined.

## References

- Check reference types when the function contract requires a specific type.
- Avoid unnecessary copying of complex data structures.
- Do not modify caller-owned references unless explicitly documented.

## Error Handling

- Follow the existing error handling conventions.
- Provide meaningful error messages.
- Do not silently ignore unexpected errors.