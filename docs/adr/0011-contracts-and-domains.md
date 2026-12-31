# ADR 0011: a data product is a file with a promise

**Status:** accepted, December 2026

**Context.** Data mesh has four ideas: teams own their data, data is a product, the platform is self-service, and rules are checked by computers. Without the last two, the first two are only meetings.

**Decision.** A domain team writes one contract file in `data-products/`. The platform turns it into:
- a dataset whose readers are named groups, and only the producer may write;
- quality rules, checked after every build;
- an entry in Knowledge Catalog with owner, description and access groups;
- a check in every pull request: a breaking change needs a new major version.

**Consequences.**
- A team needs no Terraform to publish a product. That is the point.
- A new allowed value is a **breaking** change. Consumers wrote code for the old list.
- One project holds every domain for now. With more teams, give each its own project and keep the contract unchanged.
- Old and new major versions must live side by side for a while. Agree on the end date before you start.
