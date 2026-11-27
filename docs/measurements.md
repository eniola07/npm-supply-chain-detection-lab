# One measurement

This file is a record of one run. It does not replace the unvalidated resource targets in the README. Those targets are still for a 16 GB machine running the local Elastic profile, and for an 8 GB machine running the workload against Elastic Cloud. Neither of those profiles was started here.

| Item | Value |
| --- | --- |
| Date | 2026-11-27 |
| Architecture | x86_64. The arm64 image variants were not executed. |
| Docker | 29.1.3, overlay2 |
| What ran | `make test` (which ends in `make clean`), then `make up`, then `make simulate` a second time while memory was sampled |

`docker stats` samples about every 2 seconds during the second simulate:

| Container | Highest sample | Steady reading after simulate | Cap |
| --- | --- | --- | --- |
| workload | 34.47 MiB | 6.6 MiB | 1 GiB |
| verdaccio | 102.7 MiB | 102.6 MiB | none (host limit shown as 15.63 GiB) |
| listener | 10.27 MiB | 9.5 MiB | 128 MiB |

A 2 second sample can miss a shorter spike. The workload figure is the container cgroup, not the size of the image.

Image sizes reported by `docker images` on this machine:

| Image | Size |
| --- | --- |
| workload image | 530 MB |
| listener image | 227 MB |
| `verdaccio/verdaccio:6.11.3` | 230 MB |
| `node:22.23.4-bookworm-slim` | 227 MB |

`docker system df` at the same time: images 867.5 MB total, build cache 410.2 MB. The build cache is from constructing the images on this machine. A registry pull would not include it. Named volumes after simulate were a few kilobytes of registry data, not a meaningful disk cost.

Elasticsearch, Kibana, and Elastic Agent 9.5.7 were not started. `docker manifest inspect` showed `linux/amd64` and `linux/arm64` for all three tags. No RAM or disk figure for the local stack profile was measured, and the agent was not enrolled.
