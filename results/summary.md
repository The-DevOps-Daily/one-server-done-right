# Results

Server-side revision: ff2f135 (scripts: 80ea4a5, ff2f135)

## provision

```json
[
  {
    "name": "onebox-1gb",
    "size": "s-1vcpu-1gb",
    "image": "ubuntu-26-04-x64",
    "region": "fra1",
    "droplet_id": "625544586",
    "host": "207-154-247-141.sslip.io",
    "code_rev": "ff2f135",
    "code_dirty": false,
    "server_rev": "ff2f135",
    "started_at": "2026-12-02T08:38:36Z",
    "s_to_active": 36.707,
    "s_to_first_https": 315.503,
    "s_to_ready": 354.579,
    "boots": 1
  },
  {
    "name": "onebox-512mb",
    "size": "s-1vcpu-512mb-10gb",
    "image": "ubuntu-26-04-x64",
    "region": "fra1",
    "droplet_id": "625544585",
    "host": "104-248-43-68.sslip.io",
    "code_rev": "ff2f135",
    "code_dirty": false,
    "server_rev": "ff2f135",
    "started_at": "2026-12-02T08:38:36Z",
    "s_to_active": 31.843,
    "s_to_first_https": 247.801,
    "s_to_ready": 281.601,
    "boots": 1
  }
]
```

## idle

```json
[
  {
    "code_rev": "80ea4a5",
    "code_dirty": false,
    "server_rev": "ff2f135",
    "recorded_at": "2026-12-02T08:50:43Z",
    "name": "onebox-1gb",
    "mem_total_mb": 956,
    "mem_used_mb": 300,
    "mem_available_mb": 655,
    "swap_total_mb": 1911,
    "swap_used_mb": 0,
    "service_mb": {
      "app": 203,
      "postgres": 227,
      "caddy": 58,
      "do_agents": 30
    },
    "service_anon_mb": {
      "app": 30,
      "postgres": 5,
      "caddy": 9
    },
    "versions": {
      "kernel": "7.0.0-44-generic",
      "node": "v26.14.0",
      "postgres": "18.6",
      "caddy": "v2.11.9",
      "restic": "0.18.1"
    }
  },
  {
    "code_rev": "80ea4a5",
    "code_dirty": false,
    "server_rev": "ff2f135",
    "recorded_at": "2026-12-02T08:50:46Z",
    "name": "onebox-512mb",
    "mem_total_mb": 453,
    "mem_used_mb": 209,
    "mem_available_mb": 243,
    "swap_total_mb": 905,
    "swap_used_mb": 98,
    "service_mb": {
      "app": 37,
      "postgres": 50,
      "caddy": 45,
      "do_agents": 19
    },
    "service_anon_mb": {
      "app": 8,
      "postgres": 0,
      "caddy": 6
    },
    "versions": {
      "kernel": "7.0.0-44-generic",
      "node": "v26.14.0",
      "postgres": "18.6",
      "caddy": "v2.11.9",
      "restic": "0.18.1"
    }
  }
]
```

## kill

```json
[
  {
    "name": "onebox-512mb",
    "units": {
      "app": {
        "ms_to_healthy": [
          "2499"
        ]
      }
    }
  }
]
```

## checks

```json
[
  {
    "name": "onebox-1gb",
    "passed": 33,
    "total": 33,
    "failed": []
  },
  {
    "name": "onebox-512mb",
    "passed": 33,
    "total": 33,
    "failed": []
  }
]
```
