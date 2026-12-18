#!/usr/bin/env bash

# Own converter and runtime (2026-12): the Sunder files now come from the Sunder converter's own XSL (converter/sunder),
# not from the Goose output translated as said below, and the runtime class files in worksunder J2SEForSunderLibrarySunderM are
# Sunder source (the Goose route that first made them is retired: planned_language_build/sunder/retired_goose_route).
# Checks the Sunder files the Sunder converter generated. The files were once the Goose converter's output translated to Sunder
# (GooseToSunderTranslator), so a project is one program like Goose: the runtime (allbinary_java.sunder, the class files,
# allbinary_sunder_c.sunder and allbinary_sunder.h), the Sunder of the dependencies (META-INF/sunder/src of their jars) and
# this project are one tree (SunderProgramGenerator reads the folders in that order, a later file replacing an earlier one
# of the same path, as a cp -R of them would; nothing is copied or deleted) and SunderProgramGenerator writes
# jprogram.sunder (namespace jprog, the runtime, class id constants, every file, method dispatchers, field accessors, jisa,
# jclassname, jmain running every static initializer, and stubs for members of classes of dependencies Maven does not add,
# which are reported) and jmain.sunder (main calls jprog::jmain()). The check:
# - SunderProgramGenerator: a missing class, an unresolved member (method, field, inherited or unqualified name) or a
#   function defined twice fails (a later function the same as the earlier one up to its p_/l_ names is dropped with a
#   note: Java overloads with the same Goose kinds, microemu ImplFactory register),
# - sunder-compile (ashn-dot-dev/sunder, built in WSL Ubuntu-26.04 in ~/allbinary_wsl/src/sunder) parses, resolves and
#   type checks every function of the program (an undeclared name, a wrong argument count or type, a non bool condition,
#   a duplicate declaration, a syntax error fail), writes C and compiles and links it with gcc (allbinary_sunder.h
#   included: a C part declared with other types fails),
# - the program runs: every static initializer. An exception a static initializer leaves is reported ("Sunder static
#   initializer X__clinit left exception ...") and reset, not a failure (Tier 3, as Hare, Cyber and GNU Awk: microemu
#   Alert, List, DateField, Launcher and PushRegistry throw in Java too without a device); a Sunder runtime error, a
#   crash, a timeout, a nonzero exit or System.exit in an initializer fails.
# - Sunder integration s1 (2026-12-13, Wave/ASM/C3/Teal check standard): the generator prints "Sunder static
#   initializers to run: N" and a key line with a random key per generation; the last two non-empty lines of the run
#   (CR stripped, copied back by sunder_wsl_check.sh) must be exactly that key line and "Sunder static initializers run: N
#   (K left an exception)" with K = the exception reports printed (a fake count line printed by converted code fails). The
#   generator's exit status is checked, no retries, no sed/awk.
# sunder-compile and the program run in WSL (wsl.exe -d Ubuntu-26.04, sunder_wsl_check.sh; since the Tier 2 filter fix s1 on
# the remote PC fudd1 through sunder_wsl_remote.sh, SUNDER_WSL_HOST=local for this computer's WSL); the generator runs here
# (Windows Java).
# This project's sources are written to <output>/src.
# Arguments: source_dir output_dir object_dir dependency_dir runtime_dir compiler "flags" artifactId fail_on_error
# compiler: the sunder-compile path inside WSL (a Linux path, used as it is); flags: more C compiler flags (SUNDER_CFLAGS)

set -uo pipefail

export PATH="/usr/local/bin:/usr/bin:/bin:$PATH"
export LC_ALL=C

source_dir="$(cygpath -u "$1")"
output_dir="$(cygpath -u "$2")"
object_dir="$(cygpath -u "$3")"
dependency_dir="$(cygpath -u "$4")"
runtime_dir="$(cygpath -u "$5")"
# The sunder-compile executable inside WSL (a Linux path, used as it is)
compiler="$6"
read -r -a compiler_flags <<< "$7"
artifact="$8"
fail_on_error="${9:-true}"
generator="G:/mnt/bc/mydev/work/allbinary_src/JavaAsXmlToLanguageLibraryM/src/main/java/org/allbinary/converter/sunder/SunderProgramGenerator.java"
wsl_check="/mnt/g/mnt/bc/mydev/work/allbinary_src/JavaAsXmlToLanguageLibraryM/planned_language_build/sunder/sunder_wsl_check.sh"
wsl="/cygdrive/c/Windows/System32/wsl.exe"
distribution="${SUNDER_WSL_DISTRIBUTION:-Ubuntu-26.04}"
# Sunder Tier 2 filter fix s1 (2026-12-17, Hare s1 / Mojo s4 / Hack s1 pattern): WSL runs on the remote Windows PC fudd1.
# SUNDER_WSL_HOST (default fudd1) selects the transport of the same WSL call: sunder_wsl_remote.sh (SUNDER_WSL_REMOTE
# overrides) copies the inputs to C:/allbinary_remote/sunder/build/<artifactId> there with scp, runs the call there through
# ssh + wsl.exe, stops what is left of the module there when it did not pass, and copies sunder.log and run.out back, with the
# remote exit status (a lost connection fails); SUNDER_WSL_HOST=local runs this computer's wsl.exe as before
wsl_host="${SUNDER_WSL_HOST:-fudd1}"
wsl_remote="$(cygpath -u "${SUNDER_WSL_REMOTE:-G:/mnt/bc/mydev/work/allbinary_src/JavaAsXmlToLanguageLibraryM/planned_language_build/sunder/sunder_wsl_remote.sh}")"

if [ ! -d "$source_dir" ]; then
    echo "No Sunder sources: $source_dir"
    exit 0
fi

mkdir -p "$output_dir/src" "$output_dir/modules/$artifact" "$object_dir"
cp -R "$source_dir/." "$output_dir/src/"
# The sources again under modules/<artifactId>: all dependency jars are unpacked into one folder, so a class two modules
# have (a platform variant and its No*/Null*/None* stub) is only told apart there
cp -R "$source_dir/." "$output_dir/modules/$artifact/"
echo "Sunder files: $(find "$source_dir" -type f -name '*.sunder' | wc -l)"

# The folders of the program in order (a later folder's file replaces an earlier one's of the same path)
folders=("$(cygpath -m "$runtime_dir")")
if [ -d "$dependency_dir/src" ]; then
    folders+=("$(cygpath -m "$dependency_dir/src")")
fi
# A file more dependency modules have: the one of a module that is not a No*/Null*/None* stub, else the one with more
# functions (a superset satisfies code written against the smaller one), as for Goose
if [ -d "$dependency_dir/modules" ]; then
    perl -e '
        use strict;
        my ($modules, $list, $modules_windows) = @ARGV;
        open(LIST, ">", $list) or die "can not write $list";
        my %candidates;
        opendir(my $dir, $modules) or exit 0;
        my @names = sort grep { !/^\./ && -d "$modules/$_" } readdir($dir);
        closedir($dir);
        for my $module (@names) {
            my @stack = ("");
            while (@stack) {
                my $relative = shift @stack;
                my $path = $relative eq "" ? "$modules/$module" : "$modules/$module/$relative";
                if (-d $path) {
                    opendir(my $sub, $path) or next;
                    push @stack, map { $relative eq "" ? $_ : "$relative/$_" } grep { !/^\./ } readdir($sub);
                    closedir($sub);
                } elsif ($relative =~ /\.sunder$/) {
                    push @{$candidates{$relative}}, $module;
                }
            }
        }
        sub stub { return $_[0] =~ /^(No|Null|None)[A-Z]/ ? 1 : 0; }
        sub members {
            my ($file) = @_;
            open(my $in, "<", $file) or return 0;
            my $count = 0;
            while (my $line = <$in>) { $count++ if $line =~ /^func /; }
            close($in);
            return $count;
        }
        for my $relative (sort keys %candidates) {
            my @list = @{$candidates{$relative}};
            next if @list < 2;
            my $best = $list[0];
            for my $module (@list[1..$#list]) {
                my ($a, $b) = (stub($best), stub($module));
                if ($a != $b) {
                    $best = $module if $a;
                } elsif (members("$modules/$module/$relative") > members("$modules/$best/$relative")) {
                    $best = $module;
                }
            }
            print "Sunder duplicate file $relative: using $best (of @list)\n";
            print LIST "$relative\t$modules_windows/$best/$relative\n";
        }
        close(LIST);
    ' "$dependency_dir/modules" "$object_dir/duplicates.txt" "$(cygpath -m "$dependency_dir/modules")"
    folders+=("-filelist=$(cygpath -m "$object_dir/duplicates.txt")")
fi
folders+=("$(cygpath -m "$source_dir")")

# Sunder integration s1 (Wave s1 / ASM s1 / C3 / Teal check standard): the generator's exit status is its own (not a pipe
# stage's), its output CR-stripped; it prints "Sunder static initializers to run: N" and "Sunder static initializers key: R"
# (R random per generation)
java -Xmx2g "$generator" "-program=$(cygpath -m "$object_dir/jprogram.sunder")" -clinits "${folders[@]}" > "$object_dir/generator.out" 2>&1
generator_status=$?
generated="$(tr -d '\r' < "$object_dir/generator.out")"
if [ "$generator_status" != "0" ]; then
    echo "$generated" | tail -40
    echo "Sunder generator failed: exit $generator_status"
    echo "Sunder build failed: $artifact" >&2
    exit 1
fi
echo "$generated" | grep -v '^Sunder program: same name interface'
to_run="$(echo "$generated" | grep -E '^Sunder static initializers to run: [0-9]+$' | grep -o -E '[0-9]+$')"
key_line="$(echo "$generated" | grep -E '^Sunder static initializers key: [0-9a-f]+$' | head -1)"
if [ -z "$to_run" ] || [ -z "$key_line" ]; then
    echo "Sunder generator printed no to-run/key line"
    echo "Sunder build failed: $artifact" >&2
    exit 1
fi
cp "$runtime_dir/allbinary_sunder.h" "$runtime_dir/allbinary_sunder_c.sunder" "$object_dir/"
# The classes the program has, so an optional dependency adder adds only classes no file defines
grep -h -o -E "^# j(class|interface) [A-Za-z0-9_]+" "$object_dir/jprogram.sunder" | grep -o -E '[A-Za-z0-9_]+$' | sort -u > "$object_dir/defined.txt"

# sunder-compile and the run in WSL: the object dir as a WSL path (G:/x -> /mnt/g/x)
windows_object_dir="$(cygpath -m "$object_dir")"
drive="$(echo "${windows_object_dir:0:1}" | tr 'A-Z' 'a-z')"
wsl_object_dir="/mnt/$drive${windows_object_dir:2}"
# SUNDER_RUN_TIMEOUT (seconds, default 120 in the WSL half) reaches WSL through WSLENV when it is set
if [ -n "${SUNDER_RUN_TIMEOUT:-}" ]; then
    export WSLENV="SUNDER_RUN_TIMEOUT/u${WSLENV:+:$WSLENV}"
fi
# The run output the WSL half copies back (emptied first: an old one never counts)
: > "$object_dir/run.out"
# A bounded wait: a WSL that stops answering (its VM restarted) fails the module instead of blocking the build (Sunder integration s1 newt3: 2700 s, the 47700-function SWT program needs about 9 min of sunder-compile and more of gcc)
if [ "$wsl_host" = "local" ]; then
    timeout -k 30 "${SUNDER_WSL_TIMEOUT:-2700}" "$wsl" -d "$distribution" -- bash "$wsl_check" "$wsl_object_dir" "$artifact" "$compiler" "${compiler_flags[@]}" > "$object_dir/wsl.out" 2>&1
    status=$?
else
    timeout -k 30 "${SUNDER_WSL_TIMEOUT:-2700}" bash "$wsl_remote" "$distribution" "$wsl_check" "$wsl_object_dir" "$artifact" "$compiler" "${compiler_flags[@]}" > "$object_dir/wsl.out" 2>&1
    status=$?
    if [ "$status" = "124" ] || [ "$status" = "137" ]; then
        # The transport itself was timed out or killed: stop what is left of this module on fudd1 (never a pass)
        SUNDER_WSL_STOP_ONLY=1 bash "$wsl_remote" "$distribution" "$artifact" >> "$object_dir/wsl.out" 2>&1
    fi
fi
tr -d '\000' < "$object_dir/wsl.out" | tr -d '\r' | grep -v -i -E 'hyper-v|mirrored|dns tunn|^wsl:|Falling back to NAT'
errors=0
if [ "$status" != "0" ]; then
    errors=$((errors + 1))
else
    # The last two non-empty run lines (CR stripped) must be exactly this generation's key line and
    # "Sunder static initializers run: N (K left an exception)" with the generator's N and K = the exception reports printed
    tr -d '\r' < "$object_dir/run.out" | grep -v -E '^[[:space:]]*$' > "$object_dir/run.lines"
    reports="$(grep -c -E '^Sunder static initializer .* left exception ' "$object_dir/run.lines")"
    last_line="$(tail -1 "$object_dir/run.lines")"
    before_last="$(tail -2 "$object_dir/run.lines" | head -1)"
    expected="Sunder static initializers run: $to_run ($reports left an exception)"
    if [ "$(wc -l < "$object_dir/run.lines")" -lt 2 ]; then
        echo "Sunder the run printed fewer than two lines"
        errors=$((errors + 1))
    elif [ "$last_line" != "$expected" ]; then
        echo "Sunder the last run line is not \"$expected\": \"$last_line\""
        errors=$((errors + 1))
    elif [ "$before_last" != "$key_line" ]; then
        echo "Sunder the line before the count line is not this build's key line: \"$before_last\""
        errors=$((errors + 1))
    else
        echo "Sunder run checked: $to_run static initializers, $reports left an exception, key line ok"
    fi
fi
# A class no file of the program defines (an optional dependency of a dependency or a Java library class the runtime
# does not have), a member the program does not have, or a function defined twice: the module fails, so the dependency is
# added or the converter is fixed
stubbed="$(echo "$generated" | grep -c -E '^Sunder (missing class|unresolved|duplicate function|duplicate):')"
errors=$((errors + stubbed))
if [ "$errors" = "0" ]; then
    echo "Sunder compiled: $artifact"
    exit 0
fi
echo "Sunder errors: $errors (sunder-compile/run exit $status)"
echo "Sunder build failed: $artifact" >&2
if [ "$fail_on_error" = "true" ]; then
    exit 1
fi
exit 0
