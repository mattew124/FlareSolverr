.PHONY: ship
ship: ## Merge a green pull request: make ship PR=<number>
	@test -n "$(PR)" || { echo 'usage: make ship PR=<number>'; exit 2; }
	scripts/ship.sh $(PR)
