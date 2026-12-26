# Prerequisite variables
SOURCEDIR := src
OUTPUTDIR := build

TARGETS := $(shell find $(SOURCEDIR) -mindepth 1 -maxdepth 1 -type d)
TARGETS := $(TARGETS:$(SOURCEDIR)/%=$(OUTPUTDIR)/%.jar)

# Add all jars to classpath and allow compiling with private API
JCFLAGS := -cp "$(subst $() $(),:,$(wildcard $(SOURCEDIR)/*/):$(wildcard libs/*/*.jar))" -XDignore.symbol.file -implicit:none

all: $(TARGETS)
	
# Compile each jar in one go, into a folder of its own. One javac per file meant
# parallel builds overwrote each other's output and produced broken jars.
.SECONDEXPANSION:
$(OUTPUTDIR)/%.compiled: $$(shell find $(SOURCEDIR)/$$* -name '*.java')
	@echo "Compiling $*"
	@mkdir -p $(OUTPUTDIR)/$*
	@$(BOOTJDK)/javac $(JCFLAGS) -d $(OUTPUTDIR)/$* $^
	@touch $@

$(OUTPUTDIR)/launcher.jar: $(OUTPUTDIR)/launcher.compiled
	@set -e
	@echo "Creating $@"
	@$(BOOTJDK)/jar -cf $@ -C $(basename $@) .

$(OUTPUTDIR)/lwjgl.jar: $(OUTPUTDIR)/lwjgl.compiled
	@set -e
	@echo "Creating $@"
	@mkdir -p $(OUTPUTDIR)/lwjgl_lib
	@cd $(OUTPUTDIR)/lwjgl_lib && find ../../libs/lwjgl -name 'lwjgl*.jar' -exec $(BOOTJDK)/jar -xf {} \; && rm -rf META-INF
	@cp -R $(OUTPUTDIR)/lwjgl/* $(OUTPUTDIR)/lwjgl_lib/
	@$(BOOTJDK)/jar -cf $@ -C $(OUTPUTDIR)/lwjgl_lib .

$(OUTPUTDIR)/patchjna_agent.jar: $(OUTPUTDIR)/patchjna_agent.compiled
	@set -e
	@mv $(basename $@)/com/sun/jna/Platform.class $(basename $@)/com/sun/jna/Platform.class.patch
	@echo "Creating $@"
	@$(BOOTJDK)/jar -cfm $@ $(SOURCEDIR)/patchjna_agent.txt -C $(basename $@) .

clean:
	rm -rf $(OUTPUTDIR)

.SUFFIXES: .java
.PHONY: all clean
