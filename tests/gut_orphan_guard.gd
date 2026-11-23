extends GutHookScript
## GUT post-run hook: fail the suite if any Object/Node was leaked.
##
## Kept under tests/ so it is discovered by the test tooling but never counted
## as production code by the coverage gate.

func run() -> void:
	var count: int = gut.get_orphan_counter().get_count()
	if count > 0:
		gut.logger.error("Orphan guard failed: %d unreleased object(s)" % count)
		set_exit_code(1)
	else:
		gut.logger.orphan("Orphan guard passed: 0 unreleased objects")
