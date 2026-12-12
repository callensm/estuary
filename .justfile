build:
    mix deps.get && mix compile --warnings-as-errors

fmt:
    mix format

lint:
    mix format --check-formatted && mix credo && mix dialyzer

test:
    mix test --no-start

ci: build lint test
