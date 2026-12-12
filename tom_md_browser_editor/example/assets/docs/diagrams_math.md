# Diagrams and math

## Flowchart

```mermaid
flowchart LR
    A[Start] --> B{Valid?}
    B -->|yes| C(Process)
    B -- no --> D[(Store)]
    C ==> E((Done))
    D -.-> A
```

## Sequence

```mermaid
sequenceDiagram
    participant U as User
    participant S as Server
    U->>S: request
    S-->>U: response
    Note over U,S: both online
```

## State

```mermaid
stateDiagram-v2
    [*] --> Draft
    Draft --> Review : submit
    Review --> [*]
```

## Pie

```mermaid
pie title Shares
    "A" : 40
    "B" : 60
```

## Other types

```mermaid
gantt
    title A plan
    section One
    Task :a1, 2026-01-01, 3d
```

## Math

Inline math $a^2 + b^2 = c^2$ in a sentence; money like $5 and $6 is text.

$$
\int_0^1 x^2 \, dx = \frac{1}{3}
$$
