# Results

Server-side revision: ff2f135 (scripts: 3d8b747, 71a56a0, 80ea4a5, 82ba464, ff2f135)

## Step load

| size | swap | target req/s | got req/s | p50 ms | p95 ms | p99 ms | failed % | min MemAvailable MB | max swap used MB | OOM kills | CPU % |
|---|---|---|---|---|---|---|---|---|---|---|---|
| s-1vcpu-1gb | off | 25 | 25.0 | 3.9 | 11.0 | 22.5 | 0 | 550 | 0.0 | 0 | 14 |
| s-1vcpu-1gb | off | 50 | 50.0 | 4.1 | 18.1 | 59.6 | 0 | 602 | 0.0 | 0 | 29 |
| s-1vcpu-1gb | off | 100 | 100.0 | 4.2 | 18.1 | 55.7 | 0 | 606 | 0.0 | 0 | 44 |
| s-1vcpu-1gb | off | 200 | 200.0 | 4.3 | 46.1 | 156.9 | 0 | 580 | 0.0 | 0 | 69 |
| s-1vcpu-1gb | off | 400 | 374.5 | 714.5 | 2323.8 | 2856.0 | 0 | 423 | 0.0 | 0 | 97 |
| s-1vcpu-1gb | on | 25 | 25.0 | 4.2 | 13.3 | 31.0 | 0 | 645 | 0.4 | 0 | 15 |
| s-1vcpu-1gb | on | 50 | 50.0 | 3.7 | 10.6 | 24.1 | 0 | 639 | 0.4 | 0 | 22 |
| s-1vcpu-1gb | on | 100 | 100.0 | 3.7 | 14.1 | 33.9 | 0 | 626 | 0.4 | 0 | 40 |
| s-1vcpu-1gb | on | 200 | 200.0 | 4.4 | 49.3 | 228.2 | 0 | 589 | 0.4 | 0 | 68 |
| s-1vcpu-1gb | on | 400 | 393.5 | 95.2 | 1171.1 | 1495.0 | 0 | 508 | 0.4 | 0 | 97 |
| s-1vcpu-512mb-10gb | off | 25 | 25.0 | 4.4 | 14.6 | 41.7 | 0 | 175 | 0.0 | 0 | 16 |
| s-1vcpu-512mb-10gb | off | 50 | 50.0 | 4.5 | 13.8 | 27.8 | 0 | 172 | 0.0 | 0 | 24 |
| s-1vcpu-512mb-10gb | off | 100 | 100.0 | 4.2 | 16.9 | 52.3 | 0 | 151 | 0.0 | 0 | 41 |
| s-1vcpu-512mb-10gb | off | 200 | 183.3 | 3.8 | 127.7 | 4298.8 | 0 | 99 | 0.0 | 0 | 67 |
| s-1vcpu-512mb-10gb | off | 400 | 17.9 | 6708.9 | 59463.5 | 60000.9 | 99.57 | 73 | 0.0 | 0 | 97 |
| s-1vcpu-512mb-10gb | on | 25 | 25.0 | 4.6 | 16.1 | 34.7 | 0 | 235 | 33.6 | 0 | 14 |
| s-1vcpu-512mb-10gb | on | 50 | 50.0 | 4.2 | 12.6 | 27.8 | 0 | 220 | 34.0 | 0 | 21 |
| s-1vcpu-512mb-10gb | on | 100 | 100.0 | 4.2 | 16.3 | 39.7 | 0 | 201 | 36.9 | 0 | 39 |
| s-1vcpu-512mb-10gb | on | 200 | 200.0 | 4.6 | 52.5 | 200.9 | 0 | 170 | 52.3 | 0 | 61 |
| s-1vcpu-512mb-10gb | on | 400 | 159.6 | 3029.1 | 9116.1 | 40551.1 | 7.72 | 101 | 385.9 | 0 | 71 |

## Memory spike under steady load

| size | swap | spike MB | spike job exit | OOM kills | p95 before ms | p95 during ms | errors during | min MemAvailable MB | max swap used MB |
|---|---|---|---|---|---|---|---|---|---|
| s-1vcpu-1gb | off | 768 | 137 | 1 | 27.4 | 1520.0 | 0/126 | 68 | 0.0 |
| s-1vcpu-1gb | off | 768 | 137 | 1 | 17.9 | 1131.7 | 0/104 | 120 | 0.0 |
| s-1vcpu-1gb | on | 768 | 0 | 0 | 20.0 | 63.0 | 0/4187 | 133 | 893.4 |
| s-1vcpu-1gb | on | 768 | 0 | 0 | 18.7 | 74.4 | 0/4150 | 107 | 894.9 |
| s-1vcpu-512mb-10gb | off | 384 | 137 | 1 | 16.3 | 577.9 | 0/46 | 134 | 0.0 |
| s-1vcpu-512mb-10gb | off | 384 | 137 | 1 | 17.9 | 605.2 | 0/49 | 141 | 0.0 |
| s-1vcpu-512mb-10gb | on | 384 | 0 | 0 | 15.1 | 1049.4 | 0/2631 | 71 | 467.7 |
| s-1vcpu-512mb-10gb | on | 384 | 0 | 0 | 19.2 | 85.7 | 0/2400 | 63 | 467.5 |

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
  },
  {
    "name": "onebox-restore",
    "size": "s-1vcpu-1gb",
    "image": "ubuntu-26-04-x64",
    "region": "fra1",
    "droplet_id": "625555759",
    "host": "207-154-200-1.sslip.io",
    "code_rev": "82ba464",
    "code_dirty": false,
    "server_rev": "ff2f135",
    "started_at": "2026-12-02T09:21:55Z",
    "s_to_active": 41.15,
    "s_to_first_https": 317.176,
    "s_to_ready": 348.897,
    "boots": 2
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

## reboot

```json
[
  {
    "name": "onebox-1gb",
    "size": "s-1vcpu-1gb",
    "runs": 5,
    "s_reboot_to_serving": [
      34.28,
      30.551,
      32.624,
      33.238,
      30.938
    ],
    "median_s": 32.624,
    "app_listening_s_after_kernel": [
      23.605116,
      22.522111,
      23.519039,
      24.028889,
      22.570542
    ],
    "all_back": true
  },
  {
    "name": "onebox-512mb",
    "size": "<nil>",
    "runs": 5,
    "s_reboot_to_serving": [
      26.465,
      26.471,
      26.177,
      25.971,
      26.029
    ],
    "median_s": 26.177,
    "app_listening_s_after_kernel": [
      null,
      null,
      null,
      null,
      null
    ],
    "all_back": true
  }
]
```

## kill

```json
[
  {
    "name": "onebox-1gb",
    "units": {
      "app": {
        "ms_to_healthy": [
          "2522",
          "2429",
          "2607",
          "2556",
          "2438"
        ]
      },
      "caddy": {
        "ms_to_healthy": [
          "2508",
          "2397",
          "2511",
          "2436",
          "2432"
        ]
      },
      "postgresql@18-main": {
        "ms_to_healthy": [
          "6236",
          "6230",
          "6043",
          "5994",
          "5990"
        ]
      },
      "caddy (packaged unit, no Restart= drop-in)": {
        "ms_to_healthy": [
          "n/a"
        ],
        "state_after_30s": "failed",
        "restarts": 5
      },
      "postgresql@18-main (packaged unit, no Restart= drop-in)": {
        "ms_to_healthy": [
          "timeout"
        ],
        "state_after_60s": "failed",
        "app_healthz": "500"
      }
    }
  },
  {
    "name": "onebox-512mb",
    "units": {
      "app": {
        "ms_to_healthy": [
          "2499",
          "2353",
          "2363",
          "2356",
          "2317"
        ]
      },
      "caddy": {
        "ms_to_healthy": [
          "2296",
          "2395",
          "2205",
          "2210",
          "2249"
        ]
      },
      "postgresql@18-main": {
        "ms_to_healthy": [
          "7694",
          "5991",
          "5731",
          "5694",
          "5735"
        ]
      },
      "caddy (packaged unit, no Restart= drop-in)": {
        "ms_to_healthy": [
          "n/a"
        ],
        "state_after_30s": "failed",
        "restarts": 5
      },
      "postgresql@18-main (packaged unit, no Restart= drop-in)": {
        "ms_to_healthy": [
          "timeout"
        ],
        "state_after_60s": "failed",
        "app_healthz": "500"
      }
    }
  }
]
```

## backup

```json
[
  {
    "name": "onebox-1gb",
    "code_rev": "71a56a0",
    "code_dirty": true,
    "server_rev": "ff2f135",
    "recorded_at": "2026-12-02T09:14:09Z",
    "s_backup": 13.143,
    "unit_result": "success",
    "db_bytes": 73143999,
    "uploads_bytes": 102551555,
    "repo_raw_bytes": 107368175,
    "snapshots": 1,
    "latest": {
      "id": "c3d35e7c",
      "tags": [
        "onebox"
      ],
      "paths": [
        "/etc/app/app.env",
        "/etc/onebox-version",
        "/var/lib/app/uploads",
        "/var/lib/onebox-backup/app.dump",
        "/var/lib/onebox-backup/manifest.json"
      ],
      "summary": {
        "total_bytes_processed": 108695115,
        "data_added": 108781446,
        "total_files_processed": 204
      }
    }
  }
]
```

## restore

```json
[
  {
    "code_rev": "82ba464",
    "code_dirty": false,
    "server_rev": "ff2f135",
    "recorded_at": "2026-12-02T09:28:05Z",
    "name": "onebox-restore",
    "size": "s-1vcpu-1gb",
    "s_new_server_ready": 351.472,
    "s_restore_and_checks": 13.202,
    "s_total_zero_to_restored": 366.979,
    "restore_exit": 0,
    "https_after_restore": "200",
    "newest_note_id_via_api": "209022",
    "passed": true
  }
]
```

## uptime

```json
[
  {
    "code_rev": "3d8b747",
    "code_dirty": false,
    "server_rev": "ff2f135",
    "recorded_at": "2026-12-02T09:18:59Z",
    "name": "onebox-1gb",
    "s_until_first_up": 64,
    "s_app_stopped_to_down": 117,
    "s_app_started_to_up": 53,
    "poll_interval_s": 10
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
