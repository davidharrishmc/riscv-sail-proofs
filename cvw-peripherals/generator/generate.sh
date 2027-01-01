#!/usr/bin/env bash
# generate.sh: SystemVerilog of the SiFive blocks.  Needs Java 11 to 21; everything else is downloaded to <work>
# usage: generate.sh <directory of fetch.sh> <work directory> <output directory>
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
set -euo pipefail
tp=$(cd "$1" && pwd); mkdir -p "$2" "$3"; work=$(cd "$2" && pwd); out=$(cd "$3" && pwd)
here=$(cd "$(dirname "$0")" && pwd)
jar=$work/sbt-launch-1.10.7.jar
[ -s "$jar" ] || curl -sSfL -o "$jar" https://repo1.maven.org/maven2/org/scala-sbt/sbt-launch/1.10.7/sbt-launch-1.10.7.jar
echo "3cca02818047327a83efde776103a1ef92f76f72c062badbbb062499a3270c07  $jar" | sha256sum --check --quiet
mkdir -p "$work/build/project"
cp "$here/build.sbt" "$work/build/"; cp "$here/project/build.properties" "$work/build/project/"; rm -rf "$work/build/src"; cp -r "$here/src" "$work/build/"
cd "$work/build"
export COURSIER_CACHE=$work/coursier
java -Xmx2500m -Xss16m -XX:+UseSerialGC -Dtp="$tp" -Dsbt.global.base="$work/sbt" -Dsbt.boot.directory="$work/sbt/boot" -Dsbt.ivy.home="$work/ivy" -Dsbt.color=false -Dsbt.supershell=false -Dsbt.server.autostart=false -Dsbt.log.noformat=true \
  -jar "$jar" "runMain Generate $out"
(cd "$out" && sha256sum --check "$here/rtl.sha256")
