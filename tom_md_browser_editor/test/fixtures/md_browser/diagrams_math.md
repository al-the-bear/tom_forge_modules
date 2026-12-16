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
    state Review {
        [*] --> Reading
        Reading --> Commenting
        Commenting --> [*]
    }
    note right of Draft : editable
    Review --> [*]
```

## Pie

```mermaid
pie title Shares
    "A" : 40
    "B" : 60
```

## Class

```mermaid
classDiagram
    class Animal {
        <<abstract>>
        +String name
        +move(int distance) void
    }
    Animal <|-- Dog
    Dog "1" *-- "4" Leg : has
    Dog : +bark() void
```

## Entity relationship

```mermaid
erDiagram
    CUSTOMER ||--o{ ORDER : places
    ORDER ||--|{ LINE_ITEM : contains
    CUSTOMER {
        string id PK
        string name
    }
```

## Gantt

```mermaid
gantt
    title A plan
    dateFormat YYYY-MM-DD
    section One
    Task :done, a1, 2026-01-01, 3d
    Next :active, a2, after a1, 4d
    section Two
    Check :crit, 2026-01-05, 2d
    Release :milestone, 2026-01-09, 0d
```

## Other types

```mermaid
journey
    title A day
    section Morning
      Wake up: 3: Me
```

## Math

Inline math $a^2 + b^2 = c^2$ in a sentence; money like $5 and $6 is text.

$$
\int_0^1 x^2 \, dx = \frac{1}{3}
$$
