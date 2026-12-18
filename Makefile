.PHONY: help # generate list of targets with descriptions                                                                
help:
	@echo "--------------------------------------------------------------------"
	@echo "glm_cidr: library to help with ip addresses and subnets" 
	@echo ""
	@echo "build and test library:"
	@echo ""
	@echo "  make all"
	@echo ""
	@echo "--------------------------------------------------------------------"
	@echo ""
	@grep '^.PHONY: .* #' Makefile | sed 's/\.PHONY: \(.*\) # \(.*\)/\1:\t\t\2/' | expand -t20

.PHONY: all # clean format check test lumo
all: clean format check test lumo

LUMO_DIR:=lumo_cidr

.PHONY:clean
clean:
	gleam clean

.PHONY:format
format:
	gleam format

.PHONY:check
check:
	gleam check

.PHONY:test
test:
	gleam "test"

.PHONY:
bird:
	gleam run -m birdie
	
.PHONY: lumo # prep a lumo directory for LLM assistance
lumo:
	if [ -d $(LUMO_DIR) ]; then rm -rf $(LUMO_DIR); fi
	mkdir -p $(LUMO_DIR)
	tar --exclude=".github/" --exclude=".git/" --exclude="./build" --exclude="./$(LUMO_DIR)" -cf - . | (cd $(LUMO_DIR) && tar xpf -)
	(cd $(LUMO_DIR) && find . -name "*.gleam" -exec sh -c 'for f; do mv "$$f" "$$f.txt"; done' _ {} +)
