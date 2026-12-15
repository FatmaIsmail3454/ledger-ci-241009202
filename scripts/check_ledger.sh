#!/usr/bin/env bash

failures=0

check_structure() {
    local path

    echo "Phase 1: Checking project structure..."

    for path in batches scripts tests/sample_batches; do
        if [[ ! -d "$path" ]]; then
            echo "FAIL: Missing directory $path"
            ((failures += 1))
        fi
    done

    if [[ ! -f tests/expected_output.txt ]]; then
        echo "FAIL: Missing tests/expected_output.txt"
        ((failures += 1))
    fi
}


check_scripts() {
    local script first_line

    echo "Phase 2: Checking Bash scripts..."

    for script in scripts/*.sh; do
        if [[ ! -f "$script" ]]; then
            echo "FAIL: No Bash scripts found"
            ((failures += 1))
            continue
        fi

        IFS= read -r first_line < "$script"

        if [[ "$first_line" != "#!/usr/bin/env bash" && "$first_line" != "#!/bin/bash" ]]; then
            echo "FAIL: Invalid shebang in $script"
            ((failures += 1))
        fi

        if [[ ! -x "$script" ]]; then
            echo "FAIL: $script is not executable"
            ((failures += 1))
        fi

        if ! bash -n "$script"; then
            echo "FAIL: Syntax error in $script"
            ((failures += 1))
        fi
    done
}

check_secrets() {
    local pattern='CARD_NUMBER=|CVV=|SECRET_KEY='

    echo "Phase 3: Scanning for secrets..."

    if grep -rnE --exclude="check_ledger.sh" "$pattern" batches/ scripts/; then
        echo "FAIL: Potential secrets found"
        ((failures += 1))
    else
        echo "Secret scan passed."
    fi
}

check_batches() {
    local filepath tx_id category status amount extra

    echo "Phase 4: Validating CSV batches..."

    for filepath in batches/*.csv; do
        if [[ ! -f "$filepath" ]]; then
            echo "FAIL: No CSV files found in batches/"
            ((failures += 1))
            continue
        fi

        if [[ ! -s "$filepath" ]]; then
            echo "FAIL: Empty file $filepath"
            ((failures += 1))
            continue
        fi

        while IFS=, read -r tx_id category status amount extra; do
            if [[ -z "$tx_id" || -z "$category" || -n "$extra" ]]; then
                echo "FAIL: Invalid column count or empty field in $filepath"
                ((failures += 1))
                continue
            fi

            if [[ ! "$status" =~ ^(APPROVED|DECLINED|FLAGGED)$ ]]; then
                echo "FAIL: Invalid status in $filepath: $status"
                ((failures += 1))
            fi

            if [[ ! "$amount" =~ ^[0-9]+$ ]] || (( amount <= 0 )); then
                echo "FAIL: Invalid amount in $filepath: $amount"
                ((failures += 1))
            fi
        done < "$filepath"
    done
}

check_functional_test() {
    echo "Phase 5: Running functional test..."

    if ! diff -u <(./scripts/generate_ledger.sh tests/sample_batches) tests/expected_output.txt; then
        echo "FAIL: Functional test did not match expected output"
        ((failures += 1))
    fi
}

check_structure
check_scripts
check_secrets
check_batches
check_functional_test

if (( failures == 0 )); then
    echo "RESULT: ALL CHECKS PASSED!"
    exit 0
else
    echo "RESULT: $failures CHECK(S) FAILED!" >&2
    exit 1
fi
