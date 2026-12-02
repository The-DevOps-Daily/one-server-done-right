# Results

Server-side revision: ff2f135 (scripts: 71a56a0, 80ea4a5, ff2f135)

## Step load

| size | swap | target req/s | got req/s | p50 ms | p95 ms | p99 ms | failed % | min MemAvailable MB | max swap used MB | OOM kills | CPU % |
|---|---|---|---|---|---|---|---|---|---|---|---|
| s-1vcpu-1gb | off | 25 | 25.0 | 3.9 | 11.0 | 22.5 | 0 | 550 | 0 | 0 | 14 |
| s-1vcpu-1gb | off | 50 | 50.0 | 4.1 | 18.1 | 59.6 | 0 | 602 | 0 | 0 | 29 |
| s-1vcpu-1gb | off | 100 | 100.0 | 4.2 | 18.1 | 55.7 | 0 | 606 | 0 | 0 | 44 |
| s-1vcpu-1gb | off | 200 | 200.0 | 4.3 | 46.1 | 156.9 | 0 | 580 | 0 | 0 | 69 |
| s-1vcpu-1gb | off | 400 | 374.5 | 714.5 | 2323.8 | 2856.0 | 0 | 423 | 0 | 0 | 97 |
| s-1vcpu-1gb | on | 25 | 25.0 | 4.2 | 13.3 | 31.0 | 0 | 645 | 0 | 0 | 15 |
| s-1vcpu-1gb | on | 50 | 50.0 | 3.7 | 10.6 | 24.1 | 0 | 639 | 0 | 0 | 22 |
| s-1vcpu-1gb | on | 100 | 100.0 | 3.7 | 14.1 | 33.9 | 0 | 626 | 0 | 0 | 40 |
| s-1vcpu-1gb | on | 200 | 200.0 | 4.4 | 49.3 | 228.2 | 0 | 589 | 0 | 0 | 68 |
| s-1vcpu-1gb | on | 400 | 393.5 | 95.2 | 1171.1 | 1495.0 | 0 | 508 | 0 | 0 | 97 |
| s-1vcpu-512mb-10gb | on | 25 | 25.0 | 4.6 | 16.1 | 34.7 | 0 | 235 | 34 | 0 | 14 |
| s-1vcpu-512mb-10gb | on | 50 | 50.0 | 4.2 | 12.6 | 27.8 | 0 | 220 | 34 | 0 | 21 |
| s-1vcpu-512mb-10gb | on | 100 | 100.0 | 4.2 | 16.3 | 39.7 | 0 | 201 | 37 | 0 | 39 |
| s-1vcpu-512mb-10gb | on | 200 | 200.0 | 4.6 | 52.5 | 200.9 | 0 | 170 | 52 | 0 | 61 |
| s-1vcpu-512mb-10gb | on | 400 | 159.6 | 3029.1 | 9116.1 | 40551.1 | 7.72 | 101 | 386 | 0 | 71 |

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
