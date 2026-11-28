.PHONY: up simulate clean test telemetry-up telemetry-check correlation-up correlate-now

COMPOSE ?= docker compose
export COMPOSE_PROJECT_NAME := npm-supply-chain-lab

up:
	$(COMPOSE) up -d --build --wait verdaccio listener workload

simulate: up
	$(COMPOSE) exec -T workload /opt/lab/simulate.sh

clean:
	$(COMPOSE) --profile telemetry --profile stack --profile correlation down -v --remove-orphans --timeout 30
	rm -rf var

test:
	./tests/run-safety.sh

telemetry-up:
	python3 scripts/require-fleet-env.py
	$(COMPOSE) build workload
	$(COMPOSE) --profile telemetry up -d --wait verdaccio listener dev-1 dev-2 ci-runner elastic-agent

telemetry-check: telemetry-up
	$(COMPOSE) exec -T dev-1 /opt/lab/simulate.sh
	$(COMPOSE) exec -T dev-2 /opt/lab/simulate.sh
	$(COMPOSE) exec -T -e LAB_COMMIT="$$(git rev-parse HEAD)" ci-runner /opt/lab/ci-job.sh

correlation-up:
	python3 scripts/require-elastic-env.py
	$(COMPOSE) --profile correlation up -d n8n

correlate-now:
	./scripts/correlate-now.sh
