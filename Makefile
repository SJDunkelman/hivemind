PREFIX ?= $(HOME)/.local
BINDIR ?= $(PREFIX)/bin
DISTDIR ?= dist

.PHONY: build install uninstall check clean

build:
	mkdir -p $(DISTDIR)
	cp bin/hivemind $(DISTDIR)/hivemind
	chmod +x $(DISTDIR)/hivemind

install: build
	install -d $(BINDIR)
	install -m 0755 $(DISTDIR)/hivemind $(BINDIR)/hivemind
	@echo "Installed $(BINDIR)/hivemind"

uninstall:
	rm -f $(BINDIR)/hivemind
	@echo "Removed $(BINDIR)/hivemind"

check:
	bash -n bin/hivemind

clean:
	rm -rf $(DISTDIR)
