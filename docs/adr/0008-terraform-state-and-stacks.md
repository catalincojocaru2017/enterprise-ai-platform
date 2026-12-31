# ADR 0008: four small Terraform stacks per environment

**Status:** accepted, December 2026

**Context.** One big state is simple at first. Then every plan takes minutes, every lock blocks everyone, and a typing error in a dashboard can plan a change to the network.

**Decision.** Four stacks, split by how often they change and how much breaks: `0-bootstrap`, `1-foundation`, `2-data`, `3-ai`. Same code for every environment, different variable files. Each environment has its own project and its own state bucket.

**We did not choose**
- *Terraform workspaces:* one wrong `workspace select` and dev settings reach prod.
- *A folder of copied code per environment:* the copies drift apart.
- *Terragrunt:* useful with dozens of stacks. With four, a 40-line script is easier to learn.

**Consequences.**
- Stacks share values through outputs. That is a contract: removing an output is a breaking change.
- `terraform_remote_state` lets a reader of one stack read the whole state of another. All stacks here have the same owners, so that is acceptable. With separate teams, publish the values in Parameter Manager instead.
- Bootstrap is applied by a person, because it decides what the pipeline may do.
