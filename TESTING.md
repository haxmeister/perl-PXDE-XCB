# Testing

Run `perl Makefile.PL && make && make test`. Tests without X11 always run.
Integration tests launch their own two-screen Xvfb and skip if it is missing.
Set `PXDE_XCB_REQUIRE_XVFB=1` to make missing Xvfb a failure. Set
`PXDE_XCB_XVFB=/path/to/Xvfb` to use a private binary.

By default the test server accepts Unix-domain connections only. For isolated
sandboxes that prohibit Unix sockets, `PXDE_XCB_TEST_TCP=1` enables TCP on the
test server and connects through 127.0.0.1. Use that mode only in a private
test environment: the disposable server has access control disabled.

`sh maint/test-dist.sh` builds the archive, extracts it into a new directory,
builds and tests that copy, installs into a temporary private prefix, loads
the installed module, and checks its ELF dependency on libxcb.so.1.

`sh maint/check-runtime-only.sh` fails if Python, pkg-config, system XCB
headers or the unversioned linker symlink are present. Use it before building
in dedicated runtime-only environments. Xvfb integration runs are separate
from these installation checks, since graphical tools may pull in packages.

Local results and CI coverage will be updated as implementation proceeds.

## Foundation checkpoint results

Local Debian 13, x86-64, threaded Perl 5.40.1, libxcb 1.17.0:

- 27 assertions passed, including two Xvfb screens, fork and ithreads.
- The CPAN-style archive rebuilt, passed tests, installed into a private
  prefix, and loaded. ELF NEEDED includes `libxcb.so.1`.
- No system XCB headers or `libxcb.so` development symlink are installed.
- A separate bubblewrap mount environment hid `/usr/bin` except the build
  toolchain and shell tools, plus `/usr/local` and `/opt`. The strict absence
  check passed and the archive built and installed there. Graphical tests
  skipped because this environment did not expose Xvfb. This is an isolated
  tool-visibility test, not evidence for a second distribution.
- Valgrind 3.24.0: 1,000 connection cycles, zero errors, zero definitely,
  indirectly or possibly lost bytes, unchanged descriptor count. No
  suppressions. `PERL_DESTRUCT_LEVEL=2` makes Perl release its interpreter
  allocations instead of retaining them until process exit.
- Running the fork regression under Valgrind also confirms the documented
  child-only inherited libxcb allocation is abandoned. Do not call that a
  leak-free fork path. The normal-process stress test does not fork with
  live connections. Close connections before forking a long-lived child.

Reproduce memory checks after building:

```
PERL_DESTRUCT_LEVEL=2 valgrind --error-exitcode=99 --leak-check=full \
  --show-leak-kinds=definite,indirect \
  --errors-for-leak-kinds=definite,indirect perl -Mblib xt/stress.pl
```

CI is configured for runtime-only Debian 12/13, Ubuntu 22.04/24.04, Fedora,
Arch and Alpine, plus Debian ARM64; each then adds Xvfb and tests the archive
again. Separate jobs cover Perl 5.20/5.40, with and without ithreads, and
Valgrind. Configuration is not a claim that those jobs have passed.
