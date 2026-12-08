#!/bin/bash -ex
export RUST_BACKTRACE=1

# Each entry is "toolchain:target". `nightly` is the latest installed nightly.
combos=(
    "nightly-2025-10-09:x86_64-fortanix-unknown-sgx"
    "nightly-2025-10-09:x86_64-unknown-linux-gnu"
    "nightly:x86_64-fortanix-unknown-sgx"
    "nightly:x86_64-unknown-linux-gnu"
)

feature_sets=(
    ""
    "net"
    "os-ext"
    "os-poll"
    "net,os-poll"
    "net,os-ext"
    "net,os-poll,os-ext"
)

# Set CT_NO_RUN=1 to only build the tests (e.g. on a machine without SGX support).
if [ -n "${CT_NO_RUN:-}" ]; then
    run_tests_opt=(--no-run)
else
    run_tests_opt=()
fi

# On SGX, `net` needs `os-poll` (also enabled by `os-ext`).
skip_features() {
    local target="$1" features=",$2,"
    [[ "$target" == *sgx* && "$features" == *,net,* \
       && "$features" != *,os-poll,* && "$features" != *,os-ext,* ]]
}

for combo in "${combos[@]}"; do
    IFS=':' read -r toolchain target <<< "$combo"
    echo "toolchain: $toolchain"
    echo "target: $target"
    echo ""

    # remove the lockfile to avoid incompatibilities between toolchains
    rm -f Cargo.lock

    # make sure the toolchain and target are installed
    rustup toolchain install "$toolchain" --profile minimal --target "$target"

    # build examples
    cargo +"$toolchain" build --example tcp_listenfd_server --features="os-poll net" --target "$target"
    cargo +"$toolchain" build --example tcp_server --features="os-poll net" --target "$target"
    cargo +"$toolchain" build --example udp_server --features="os-poll net" --target "$target"

    # build and run tests
    for features in "${feature_sets[@]}"; do
        if skip_features "$target" "$features"; then
            continue
        fi

        cargo +"$toolchain" build --all-targets --features "$features" --target "$target"
        cargo +"$toolchain" test "${run_tests_opt[@]}" --features "$features" --target "$target"
    done
done
