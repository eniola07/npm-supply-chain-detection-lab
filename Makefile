.PHONY: up simulate clean test

COMPOSE ?= docker compose
export COMPOSE_PROJECT_NAME := npm-supply-chain-lab

up:
	$(COMPOSE) up -d --build --wait verdaccio listener workload

simulate: up
	$(COMPOSE) exec -T workload /opt/lab/simulate.sh

clean:
	$(COMPOSE) --profile telemetry --profile stack down -v --remove-orphans --timeout 30
	rm -rf var

test:
	./tests/run-safety.sh
