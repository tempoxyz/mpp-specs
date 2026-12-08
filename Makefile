.PHONY: docker-build build build-docker build-local check shell clean lint test formal site codeowners

docker-build:
	docker build -t ietf-spec-tools .

build: build-docker

build-docker:
	docker run --rm -v "$$(pwd)":/data ietf-spec-tools /data/scripts/gen.sh

build-local:
	./scripts/gen.sh

check:
	docker run --rm -v "$$(pwd)":/data ietf-spec-tools /data/scripts/check.sh

shell:
	docker run --rm -it -v "$$(pwd)":/data ietf-spec-tools bash

clean:
	rm -f artifacts/*.xml artifacts/*.html artifacts/*.txt artifacts/*.pdf

lint:
	docker run --rm -v "$$(pwd)":/data ietf-spec-tools python3 /data/scripts/lint_json_examples.py
	docker run --rm -v "$$(pwd)":/data ietf-spec-tools python3 /data/scripts/lint_frontmatter.py
	docker run --rm -v "$$(pwd)":/data ietf-spec-tools python3 /data/scripts/lint_external_section_refs.py
	docker run --rm -v "$$(pwd)":/data ietf-spec-tools python3 /data/scripts/lint_examples.py
	docker run --rm -v "$$(pwd)":/data ietf-spec-tools python3 /data/scripts/lint_problem_types.py
	docker run --rm -v "$$(pwd)":/data ietf-spec-tools python3 /data/scripts/lint_requirements.py
	docker run --rm -v "$$(pwd)":/data ietf-spec-tools python3 /data/scripts/check_requirement_ledger.py

test:
	docker run --rm -v "$$(pwd)":/data -w /data/scripts ietf-spec-tools pytest -v

# Model-check formal/ with everystate (formal/README.md).
formal:
	bash formal/check.sh

site: build
	@python3 scripts/gen_index.py
	@python3 scripts/gen_problems.py
	@python3 scripts/serve.py

# Regenerate .github/CODEOWNERS from who submitted each spec (needs full git history).
codeowners:
	python3 scripts/gen_codeowners.py
