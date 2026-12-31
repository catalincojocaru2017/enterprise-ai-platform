# 17 Timeouts between private services

**What it means.** A timeout is a network problem. A quick `403` is not: the packet arrived. Split the path into name, route, firewall, and service.

## Collect evidence first

```bash
gcloud compute forwarding-rules list --filter='name:support-db'
gcloud compute network-attachments describe platform-datastream --region europe-west4 --format='yaml(connectionEndpoints)'
gcloud dns record-sets list --zone platform-googleapis-com
gcloud compute routers get-nat-mapping-info platform --region europe-west4 | head -20
gcloud network-management connectivity-tests create t1 --source-ip-address=10.10.0.5 --source-network=projects/<project>/global/networks/platform \
  --destination-ip-address=<database address> --destination-port=5432 --protocol=TCP     # needs the Network Management API
```

## Match the evidence

| Evidence | Cause | Fix |
|---|---|---|
| The name gives a public address | The private DNS zone is missing or not attached to this network | Check the zone's network list |
| Dataflow workers start, then nothing | Workers cannot talk to each other on ports 12345 and 12346 | The firewall rule matches the worker's service account. Is it still the same account? |
| `Failed to pull image` or package errors | No way out: NAT is missing or out of ports | Raise the ports per machine. Better: put everything into the image |
| Datastream test fails, endpoint `REJECTED` | The producer project is not on the accept list | Add it to `datastream_producers` |
| Cloud SQL endpoint `PENDING` or `REJECTED` | This project is not in `allowed_consumer_projects` | Fix the database setting |
| It worked until a subnet was added | Address ranges overlap | Datastream uses 100.64.0.0/16 and 100.65.0.0/24 itself |
| Only large answers fail | Packet size limit on a VPN path | Compare the MTU of both sides |

**Prevent it:** draw the path of every connection in [the security guide](../security.md) before you build it.
