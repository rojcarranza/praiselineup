# The project's own facts, for the simulator and build scripts beside this file: another iOS app copies those scripts as they
# are and changes only this one (docs/IOS-RUNS.md). The scripts read it as shell, so no spaces around =.

# Names the task simulators, <prefix>-<task id> <device> and <prefix>-base, and the settings <prefix>_SIM_RUNTIME and
# <prefix>_SIM_POLL. Letters and digits, a letter first. The scripts touch no simulator with another name.
prefix=PL
scheme=PraiseLineup
# The Xcode project, from the checkout's root.
project=ios/$scheme.xcodeproj
bundle_id=com.rojcarranza.praiselineup
# IPHONEOS_DEPLOYMENT_TARGET in the project: a simulator runtime below it cannot run the app.
lowest_ios=27.0
# The devices task_simulator.sh takes as --device iphone, which is its default, and --device ipad.
iphone="iPhone 18 Pro"
ipad="iPad Pro 11-inch (M5)"
# The folder under ~/Library/Caches that holds the line for a simulator place and the records of waiting simulators.
cache=praiselineup
