// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// Builds the SiFive blocks with Chisel, from the directories that fetch.sh made.  -Dtp=<directory>
val tp = file(sys.props.getOrElse("tp", sys.error("-Dtp=<directory of fetch.sh>")))
ThisBuild / scalaVersion := "2.13.16"
ThisBuild / scalacOptions ++= Seq("-deprecation", "-unchecked", "-Ymacro-annotations", "-nowarn")
val chisel = Seq(
  libraryDependencies += "org.chipsalliance" %% "chisel" % "6.7.0",
  addCompilerPlugin("org.chipsalliance" % "chisel-plugin" % "6.7.0" cross CrossVersion.full))
def part(name: String, source: File, resources: Option[File] = None) = Project(name, file("parts") / name).settings(chisel).settings(
  Compile / unmanagedSourceDirectories := Seq(source),
  Compile / unmanagedResourceDirectories := resources.toSeq)

lazy val cde       = part("cde", tp / "cde/cde/src/chipsalliance/rocketchip")
lazy val macros    = part("macros", tp / "rocket-chip/macros/src/main/scala").settings(libraryDependencies += "org.scala-lang" % "scala-reflect" % "2.13.16")
lazy val hardfloat = part("hardfloat", tp / "hardfloat/hardfloat/src/main/scala")
lazy val diplomacy = part("diplomacy", tp / "diplomacy/diplomacy/src/diplomacy").dependsOn(cde).settings(libraryDependencies += "com.lihaoyi" %% "sourcecode" % "0.3.1")
lazy val rocket    = part("rocket", tp / "rocket-chip/src/main/scala", Some(tp / "rocket-chip/src/main/resources")).dependsOn(hardfloat, macros, diplomacy, cde).settings(
  libraryDependencies ++= Seq("com.lihaoyi" %% "mainargs" % "0.5.0", "org.json4s" %% "json4s-jackson" % "4.0.5", "org.scala-graph" %% "graph-core" % "1.13.5"))
lazy val blocks    = part("blocks", tp / "rocket-chip-blocks/src/main/scala").dependsOn(rocket)
lazy val root      = (project in file(".")).settings(chisel).settings(Compile / unmanagedSourceDirectories := Seq(file("src"))).dependsOn(blocks)
