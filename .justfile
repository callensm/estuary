build:
    mix deps.get && mix compile --warnings-as-errors


lint:
    mix dialyzer && mix credo

test:
    mix test --no-start

ci: build lint test
