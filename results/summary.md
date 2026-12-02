# Results

Server-side revision: 87e5f57 (scripts: 87e5f57, f4011a8)

## provision

```json
[
  {
    "name": "onebox-1gb",
    "size": "s-1vcpu-1gb",
    "image": "ubuntu-26-04-x64",
    "region": "fra1",
    "droplet_id": "625534914",
    "host": "164-92-181-79.sslip.io",
    "code_rev": "87e5f57",
    "code_dirty": true,
    "started_at": "2026-12-02T08:01:05Z",
    "s_to_active": 37.51,
    "s_to_first_https": 328.98,
    "s_to_ready": 361.977,
    "boots": 1
  },
  {
    "name": "onebox-512mb",
    "size": "s-1vcpu-512mb-10gb",
    "image": "ubuntu-26-04-x64",
    "region": "fra1",
    "droplet_id": "625534917",
    "host": "138-68-108-72.sslip.io",
    "code_rev": "87e5f57",
    "code_dirty": true,
    "started_at": "2026-12-02T08:01:05Z",
    "s_to_active": 41.675,
    "s_to_first_https": 294.126,
    "s_to_ready": 330.104,
    "boots": 2
  }
]
```

## checks

```json
[
  {
    "name": "onebox-1gb",
    "passed": 32,
    "total": 32,
    "failed": []
  },
  {
    "name": "onebox-512mb",
    "passed": 32,
    "total": 32,
    "failed": []
  }
]
```
