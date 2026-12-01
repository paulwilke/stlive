"
stlive test run [TARGET ...] [--timeout MS] [--keep-sessions] [--discard-sessions] [--skips-fail]
	[--fresh --load BASELINE --repository URL [--group G ...] [--keep] [--load-timeout MS] [--pharo N]]
Rust: TestCmd::Run in main.rs and src/testrun.rs (test_run, fresh_test_run).

A target is a TestCase class, a package, 'Class>>selector' or a glob pattern ('*', '?') over package and test class
names. Patterns are expanded here from the image's `test.names`; the image then runs the exact names in one run.

--fresh runs the targets in a temporary instance fresh-<pid>-<ms> (pid: the launcher's, STL_CLIENT_PID): started from
the template (StlLifecycle startQuiet:cli:opts:), the baseline loaded (`load.baseline`), the tests run, the instance
stopped and its files deleted (unless --keep). Without targets the test packages of the baseline's group Tests are
run, or else the packages the load added that end in -Tests. A load that fails or reports warnings or undeclared
names exits 6 before any test runs.

Interrupts: Rust catches SIGINT/SIGTERM itself (watch_interrupts). Here the run announces that to the launcher
(`announceInterrupts`), which then forwards the signal and waits: an StlInterrupt unwinds the run, its ifCurtailed:
block stops the temporary instance and deletes its files, and the run ends with Rust's `interrupted` answer, log line
and exit code 130/143. An interrupt while the run is already ending is resumed (Rust: the FINISHING lock). A plain
cancel after the announcement (the launcher got SIGHUP, which Rust does not catch and dies of) leaves the temporary
instance running, as Rust does.

The pure parts of testrun.rs (is_glob, glob_match, test_names_from, expand_targets, default_targets, load_problem,
test_args, test_read_timeout) are on the class side.
"
Class {
	#name : 'StlCmdTestRun',
	#superclass : 'StlCommand',
	#instVars : [
		'targets',
		'timeout',
		'keepSessions',
		'discardSessions',
		'skipsFail',
		'finishing',
		'fresh',
		'baseline',
		'repository',
		'groups',
		'keep',
		'loadTimeout',
		'pharo',
		'info',
		'cleanUpOnCancel'
	],
	#package : 'StLiveControl'
}

{ #category : 'registry' }
StlCmdTestRun class >> paths [
	^ #( 'test run' )
]

{ #category : 'messages' }
StlCmdTestRun class >> missingTargetsMessage [
	^ 'Give at least one target: a test class, a package, ''Class>>selector'', or a glob pattern such as ''Orbit-*-Tests'' (see: stlive test list)'
]

{ #category : 'messages' }
StlCmdTestRun class >> missingBaselineMessage [
	^ '--fresh needs --load <Baseline> and --repository <URL>'
]

{ #category : 'messages' }
StlCmdTestRun class >> skipsNote [
	^ 'Skipped tests count as failures (--skips-fail): exit code 1.'
]

{ #category : 'json' }
StlCmdTestRun class >> at: aKey in: anObject [
	"serde_json's value[key]: nil (null) unless anObject is an object with that key."
	^ anObject isDictionary
		ifTrue: [ anObject at: aKey ifAbsent: [ nil ] ]
		ifFalse: [ nil ]
]

{ #category : 'json' }
StlCmdTestRun class >> dig: keys in: anObject [
	"value[k1][k2]...: nil as soon as a step is missing."
	^ keys inject: anObject into: [ :obj :k | self at: k in: obj ]
]

{ #category : 'json' }
StlCmdTestRun class >> isOk: aResponse [
	"resp[""ok""] == json!(true)"
	^ (self at: 'ok' in: aResponse) == true
]

{ #category : 'json' }
StlCmdTestRun class >> arrayOrEmpty: anObject [
	"as_array().cloned().unwrap_or_default()"
	^ anObject isArray ifTrue: [ anObject ] ifFalse: [ #() ]
]

{ #category : 'json' }
StlCmdTestRun class >> u64: anObject [
	"as_u64(): a non-negative integer, else nil."
	^ (anObject isInteger and: [ anObject >= 0 ]) ifTrue: [ anObject ] ifFalse: [ nil ]
]

{ #category : 'json' }
StlCmdTestRun class >> errorMessageOf: aResponse [
	"resp[""error""][""message""].as_str().unwrap_or(""unknown error"")"
	| m |
	m := self dig: #( 'error' 'message' ) in: aResponse.
	^ m isString ifTrue: [ m ] ifFalse: [ 'unknown error' ]
]

{ #category : 'json' }
StlCmdTestRun class >> mergeResult: aDictionary into: aResponse [
	"testrun::merge_result: the keys go into result (created, or replaced when it is not an object)."
	(aResponse at: 'result' ifAbsent: [ nil ]) isDictionary ifFalse: [ aResponse at: 'result' put: OrderedDictionary new ].
	aDictionary keysAndValuesDo: [ :k :v | (aResponse at: 'result') at: k put: v ]
]

{ #category : 'targets' }
StlCmdTestRun class >> isGlob: aTarget [
	"testrun::is_glob: a target with '*' or '?' is a pattern; 'Class>>selector' never is."
	^ (aTarget includesSubstring: '>>') not and: [ aTarget anySatisfy: [ :c | c = $* or: [ c = $? ] ] ]
]

{ #category : 'targets' }
StlCmdTestRun class >> glob: aPattern matches: aName [
	"testrun::glob_match: '*' any run of characters, '?' exactly one; case-insensitive."
	| p n pi ni star resume |
	p := aPattern asLowercase.
	n := aName asLowercase.
	pi := 1.
	ni := 1.
	star := nil.
	resume := 1.
	[ ni <= n size ] whileTrue: [
		(pi <= p size and: [ (p at: pi) = $* ])
			ifTrue: [
				star := pi.
				resume := ni.
				pi := pi + 1 ]
			ifFalse: [
				(pi <= p size and: [ (p at: pi) = $? or: [ (p at: pi) = (n at: ni) ] ])
					ifTrue: [
						pi := pi + 1.
						ni := ni + 1 ]
					ifFalse: [
						star ifNil: [ ^ false ].
						pi := star + 1.
						resume := resume + 1.
						ni := resume ] ] ].
	^ (p allButFirst: pi - 1) allSatisfy: [ :c | c = $* ]
]

{ #category : 'targets' }
StlCmdTestRun class >> testNamesFrom: aResult [
	"testrun::test_names_from: { packages (name -> number of test classes). test class names }."
	| packages classes |
	packages := ((self arrayOrEmpty: (self at: 'packages' in: aResult))
		select: [ :p | (self at: 'name' in: p) isString ])
		collect: [ :p | (self at: 'name' in: p) -> ((self u64: (self at: 'test_classes' in: p)) ifNil: [ 0 ]) ].
	classes := (self arrayOrEmpty: (self at: 'test_classes' in: aResult)) select: [ :c | c isString ].
	^ { packages. classes }
]

{ #category : 'targets' }
StlCmdTestRun class >> unique: aCollection [
	"Each name once, in order."
	| out |
	out := OrderedCollection new.
	aCollection do: [ :each | (out includes: each) ifFalse: [ out add: each ] ].
	^ out asArray
]

{ #category : 'targets' }
StlCmdTestRun class >> expand: someTargets names: aNames [
	"testrun::expand_targets: { exact targets. expansion of each pattern (an OrderedDictionary) }. A pattern that
	matches nothing signals no_tests_matched with its pattern (Rust: Err(pattern), turned into the error by resolve)."
	| out expanded |
	out := OrderedCollection new.
	expanded := OrderedDictionary new.
	someTargets do: [ :target |
		(self isGlob: target)
			ifFalse: [ (out includes: target) ifFalse: [ out add: target ] ]
			ifTrue: [
				| matches |
				matches := ((aNames first select: [ :p | p value > 0 and: [ self glob: target matches: p key ] ]) collect: [ :p | p key ])
					asOrderedCollection.
				matches addAll: (aNames second select: [ :c | self glob: target matches: c ]).
				matches ifEmpty: [ self noTestsMatched: target ].
				matches do: [ :m | (out includes: m) ifFalse: [ out add: m ] ].
				expanded at: target put: matches asArray ] ].
	^ { out asArray. expanded }
]

{ #category : 'targets' }
StlCmdTestRun class >> noTestsMatched: aPattern [
	^ StlError
		code: 'no_tests_matched'
		message: 'No package with test classes and no test class matches ' , aPattern
		exit: 1
		extra: (OrderedDictionary new at: 'pattern' put: aPattern; yourself)
]

{ #category : 'targets' }
StlCmdTestRun class >> defaultTargets: aTestsGroup added: addedPackages [
	"testrun::default_targets: { targets. where they come from }: the loaded test packages of the group Tests, else the
	added packages that end in -Tests."
	| fromGroup |
	fromGroup := (self arrayOrEmpty: (self at: 'test_packages' in: aTestsGroup)) select: [ :p | p isString ].
	fromGroup ifNotEmpty: [ ^ { fromGroup asArray. 'group Tests of the baseline' } ].
	^ { (addedPackages select: [ :p | p endsWith: '-Tests' ]) asArray. 'packages the load added that end in -Tests' }
]

{ #category : 'targets' }
StlCmdTestRun class >> noDefaultTargetsMessage: aTestsGroup [
	^ aTestsGroup isDictionary
		ifTrue: [ 'The baseline has a group Tests, but none of its test packages is loaded; add --group Tests (or the group that holds the tests), or give the targets to run' ]
		ifFalse: [ 'The baseline has no group Tests and the load added no package ending in -Tests; give the targets to run' ]
]

{ #category : 'loading' }
StlCmdTestRun class >> loadProblem: aBaseline response: aResponse [
	"testrun::load_problem: why a baseline load did not come out clean, or nil."
	| loaded undeclared warnings |
	(self isOk: aResponse) ifFalse: [ ^ 'Loading ' , aBaseline , ' failed: ' , (self errorMessageOf: aResponse) ].
	loaded := self dig: #( 'result' 'loaded' ) in: aResponse.
	undeclared := self arrayOrEmpty: (self at: 'undeclared' in: loaded).
	undeclared ifNotEmpty: [
		| count names firstUser |
		count := (self u64: (self at: 'undeclared_count' in: loaded)) ifNil: [ undeclared size ].
		names := ((undeclared first: (5 min: undeclared size)) collect: [ :u | self at: 'name' in: u ]) select: [ :n | n isString ].
		firstUser := self at: 1 inArray: (self at: 'methods' in: undeclared first).
		^ 'Loading ' , aBaseline , ' left ' , count printString , ' undeclared name(s): ' , (', ' join: names)
			, (count > names size ifTrue: [ ', ...' ] ifFalse: [ '' ]) , ' (first used by '
			, (firstUser isString ifTrue: [ firstUser ] ifFalse: [ '?' ]) , ')' ].
	warnings := self arrayOrEmpty: (self at: 'warnings' in: loaded).
	warnings ifEmpty: [ ^ nil ].
	^ 'Loading ' , aBaseline , ' reported ' , warnings size printString , ' warning(s), first: '
		, ((self at: 'message' in: warnings first) ifNotNil: [ :m | m isString ifTrue: [ m ] ifFalse: [ '?' ] ] ifNil: [ '?' ])
]

{ #category : 'json' }
StlCmdTestRun class >> at: anIndex inArray: anObject [
	"value[i]: nil unless anObject is an array that long."
	^ (anObject isArray and: [ anObject size >= anIndex ]) ifTrue: [ anObject at: anIndex ] ifFalse: [ nil ]
]

{ #category : 'running' }
StlCmdTestRun class >> readTimeoutMs: aTimeoutOrNil [
	"testrun::test_read_timeout: the timeout is per test, the whole run may take minutes. u64 arithmetic as in Rust's
	release build (it wraps: --timeout 18446744073709551615 gives 14980 ms)."
	^ self budgetMs: ((self wrapU64: (aTimeoutOrNil ifNil: [ 10000 ]) * 20) max: 600000) + 15000
]

{ #category : 'running' }
StlCmdTestRun class >> loadTimeoutMs: aLoadTimeoutOrNil [
	"The read budget of load.baseline: load_timeout + 15000, wrapping like Rust's u64."
	^ self budgetMs: (aLoadTimeoutOrNil ifNil: [ 600000 ]) + 15000
]

{ #category : 'running' }
StlCmdTestRun class >> wrapU64: anInteger [
	"Rust's release build does not check overflows: u64 arithmetic wraps modulo 2^64."
	^ anInteger \\ 18446744073709551616
]

{ #category : 'running' }
StlCmdTestRun class >> budgetMs: anInteger [
	"A read budget computed in u64. Rust's set_read_timeout(Some(0)) fails and its error is ignored (`let _`): the
	read then waits without a limit."
	| ms |
	ms := self wrapU64: anInteger.
	^ ms = 0 ifTrue: [ 18446744073709551616 ] ifFalse: [ ms ]
]

{ #category : 'running' }
StlCmdTestRun class >> testArgs: someTargets timeout: aTimeoutOrNil keepSessions: keepFlag discardSessions: discardFlag [
	"testrun::test_args"
	| m |
	m := OrderedDictionary new.
	m at: 'targets' put: someTargets asArray.
	aTimeoutOrNil ifNotNil: [ m at: 'timeout' put: aTimeoutOrNil ].
	keepFlag ifTrue: [ m at: 'keep_sessions' put: true ].
	discardFlag ifTrue: [ m at: 'discard_sessions' put: true ].
	^ m
]

{ #category : 'running' }
StlCmdTestRun class >> addRunInfo: aResponse targets: someTargets expanded: anExpansion [
	"testrun::add_run_info: the targets actually run, and the expansion of each pattern."
	| extra |
	(self isOk: aResponse) ifFalse: [ ^ self ].
	extra := OrderedDictionary new.
	extra at: 'targets' put: someTargets asArray.
	anExpansion ifNotEmpty: [ extra at: 'expanded' put: anExpansion ].
	self mergeResult: extra into: aResponse
]

{ #category : 'running' }
StlCmdTestRun class >> skipsNote: aResponse skipsFail: aBoolean [
	"testrun::skips_note"
	| result |
	aBoolean ifFalse: [ ^ self ].
	result := self at: 'result' in: aResponse.
	((self u64: (self at: 'skipped' in: result)) ifNil: [ 0 ]) > 0 ifFalse: [ ^ self ].
	result at: 'skips_fail' put: true.
	result at: 'note' put: self skipsNote
]

{ #category : 'running' }
StlCmdTestRun class >> setOutcome: aResponse cli: aCli [
	"testrun::set_outcome: passed or failed, as the exit code counts it, for a run that took place."
	((self isOk: aResponse) and: [ (self dig: #( 'result' 'ran' ) in: aResponse) isNumber ]) ifFalse: [ ^ self ].
	(aResponse at: 'result') at: 'outcome' put: ((aCli exitCodeFor: aResponse) = 0 ifTrue: [ 'passed' ] ifFalse: [ 'failed' ])
]

{ #category : 'options' }
StlCmdTestRun >> readOptions [
	"clap: every option first (requires = fresh for the options of a fresh run), then the targets. The options with a
	value before the flags: a flag word standing where a value belongs must still be there to be refused."
	self refuseRepeats.
	timeout := StlLifecycle integerOption: '--timeout' args: args max: 18446744073709551615.
	baseline := self freshOption: '--load'.
	repository := self freshOption: '--repository'.
	groups := (args multiple: '--group') collect: [ :g | StlLifecycle checkedValue: g for: '--group' ].
	loadTimeout := StlLifecycle integerOption: '--load-timeout' args: args max: 18446744073709551615.
	pharo := StlLifecycle integerOption: '--pharo' args: args max: 4294967295.
	keepSessions := args flag: '--keep-sessions'.
	discardSessions := args flag: '--discard-sessions'.
	skipsFail := args flag: '--skips-fail'.
	fresh := args flag: '--fresh'.
	keep := args flag: '--keep'.
	targets := args rest.
	fresh ifFalse: [ self refuseFreshOptions ]
]

{ #category : 'options' }
StlCmdTestRun >> refuseRepeats [
	"clap: an option or flag that is not repeatable may be given once (--group may be repeated)."
	#( '--timeout' '--keep-sessions' '--discard-sessions' '--skips-fail' '--fresh' '--load' '--repository' '--keep'
	'--load-timeout' '--pharo' ) do: [ :name |
		(args occurrences: name) > 1 ifTrue: [ StlError usage: 'the argument ''' , name , ''' cannot be used multiple times' ] ]
]

{ #category : 'options' }
StlCmdTestRun >> freshOption: aName [
	^ (args option: aName) ifNotNil: [ :v | StlLifecycle checkedValue: v for: aName ]
]

{ #category : 'options' }
StlCmdTestRun >> refuseFreshOptions [
	"clap `requires = ""fresh""`."
	{ '--load' -> baseline notNil. '--repository' -> repository notNil. '--group' -> groups notEmpty. '--keep' -> keep.
	'--load-timeout' -> loadTimeout notNil. '--pharo' -> pharo notNil } do: [ :each |
		each value ifTrue: [ StlError usage: 'the following required arguments were not provided: --fresh (needed by ' , each key , ')' ] ]
]

{ #category : 'running' }
StlCmdTestRun >> run [
	self readOptions.
	cli skipsFail: skipsFail.
	cli logAs: self logLabel summary: (StlCli short: (' ' join: targets)).
	fresh ifTrue: [
		(baseline isNil or: [ repository isNil ]) ifTrue: [
			StlError code: 'missing_argument' message: self class missingBaselineMessage exit: 2 ].
		^ self runFresh ].
	targets ifEmpty: [ StlError code: 'missing_argument' message: self class missingTargetsMessage exit: 2 ].
	^ self runIn: cli target
]

{ #category : 'running' }
StlCmdTestRun >> runIn: aTarget [
	"testrun::test_run: a failure of the expansion ends with its own exit code in the log (or_exit), a failure of the
	run itself like main::die (logged with 1)."
	| resolved response |
	resolved := [ cli connection cancellableDo: [ self resolve: targets in: aTarget ] ]
		on: StlError
		do: [ :e | ^ cli finish: e asResponse exit: e exitCode ].
	response := cli connection cancellableDo: [ self runTests: resolved first in: aTarget ].
	self complete: response resolved: resolved.
	cli finish: response exit: (cli exitCodeFor: response)
]

{ #category : 'running' }
StlCmdTestRun >> resolve: someTargets in: aTarget [
	"testrun::resolve: { exact targets. expansion }; `test.names` is asked only when there is a pattern."
	| response |
	(someTargets anySatisfy: [ :t | self class isGlob: t ]) ifFalse: [ ^ { self class unique: someTargets. OrderedDictionary new } ].
	response := cli callTarget: aTarget command: 'test.names' args: OrderedDictionary new timeoutMs: 60000.
	(self class isOk: response) ifFalse: [
		StlError code: 'test_names_failed' message: 'Listing the test names failed: ' , (self class errorMessageOf: response) exit: 1 ].
	^ self class expand: someTargets names: (self class testNamesFrom: (self class at: 'result' in: response))
]

{ #category : 'running' }
StlCmdTestRun >> runTests: someTargets in: aTarget [
	^ cli
		callTarget: aTarget
		command: 'test.run'
		args: (self class testArgs: someTargets timeout: timeout keepSessions: keepSessions discardSessions: discardSessions)
		timeoutMs: (self class readTimeoutMs: timeout)
]

{ #category : 'running' }
StlCmdTestRun >> complete: aResponse resolved: resolved [
	"add_run_info, skips_note, set_outcome"
	self class addRunInfo: aResponse targets: resolved first expanded: resolved second.
	self class skipsNote: aResponse skipsFail: skipsFail.
	self class setOutcome: aResponse cli: cli
]

{ #category : 'fresh' }
StlCmdTestRun >> freshName [
	"fresh-<pid>-<ms>: the pid of the launcher (the client the user runs), the time in Unix milliseconds."
	^ 'fresh-' , ((cli envAt: 'STL_CLIENT_PID') ifNil: [ '0' ]) , '-'
		, (DateAndTime now asUTC - DateAndTime unixEpoch) asMilliSeconds printString
]

{ #category : 'fresh' }
StlCmdTestRun >> freshInfo: aName [
	"The fields every fresh answer carries in its result."
	info := OrderedDictionary new.
	info at: 'fresh' put: true.
	info at: 'kept' put: keep.
	keep ifTrue: [
		info at: 'instance' put: aName.
		info
			at: 'next'
			put: 'Debug the failing tests with: stlive -i ' , aName , ' debug list. Stop the instance with: stlive -i ' , aName , ' stop --force' ]
]

{ #category : 'fresh' }
StlCmdTestRun >> runFresh [
	"testrun::fresh_test_run. Everything runs cancellable: a cancel from the launcher (Ctrl-C) stops the temporary
	instance and deletes its files (Rust: watch_interrupts)."
	| temp interrupt |
	temp := cli target withName: self freshName.
	self freshInfo: temp name.
	StlLifecycle quietly: [ StlFiles ensureDirectory: temp dir ].
	cleanUpOnCancel := true.
	finishing := false.
	cli connection announceInterrupts.
	[ cli connection cancellableDo: [
		[ self freshRunIn: temp ] ifCurtailed: [
			(cleanUpOnCancel and: [ (self abandonedWithout: interrupt) not ]) ifTrue: [ self stopAndRemove: temp ] ] ] ]
		on: StlInterrupt
		do: [ :e |
			finishing ifTrue: [ e resume: nil ].
			finishing := true.
			interrupt := e.
			e return: nil ].
	"Only an interrupt gets here: every other path ends in end:keep:exit:response:."
	interrupt ifNotNil: [ :e | self interrupted: e in: temp ]
]

{ #category : 'fresh' }
StlCmdTestRun >> abandonedWithout: anInterruptOrNil [
	"True when the run ends without an StlInterrupt but after the exit code was sent: a plain cancel ('c') from a
	launcher that dies of another signal (SIGHUP: Rust handles only SIGINT and SIGTERM and is killed by it), or a
	panic. Rust's process is gone then without cleaning up: the temporary instance keeps running (orphaned)."
	^ anInterruptOrNil isNil and: [ cli connection exitSent ]
]

{ #category : 'fresh' }
StlCmdTestRun >> interrupted: anInterrupt in: temp [
	"testrun::watch_interrupts: the instance is stopped and its files deleted (the ifCurtailed: block did that, unless
	the run had already marked it kept), then Rust's answer with exit 130 or 143."
	| error |
	cleanUpOnCancel ifFalse: [ self stopAndRemove: temp ].
	error := StlError new
		code: 'interrupted';
		exitCode: anInterrupt exitCode;
		extra: (OrderedDictionary new at: 'signal' put: anInterrupt signalName; yourself);
		messageText: 'Interrupted by ' , anInterrupt signalName , ': the temporary instance ' , temp name
			, ' was stopped and its files deleted';
		yourself.
	^ cli finish: error asResponse exit: anInterrupt exitCode
]

{ #category : 'fresh' }
StlCmdTestRun >> freshRunIn: temp [
	| response |
	[ StlLifecycle startQuiet: temp cli: cli opts: (Dictionary new at: 'pharo' put: pharo; yourself) ]
		on: StlError
		do: [ :e | ^ self end: temp keep: false exit: e exitCode response: e asResponse ].
	temp mark: 'temporary' value: true.
	response := [ self loadAndRunIn: temp ]
		on: StlError
		do: [ :e |
			| failed |
			failed := e asResponse.
			self class mergeResult: info into: failed.
			^ self end: temp keep: keep exit: e exitCode response: failed ].
	self class mergeResult: info into: response.
	self end: temp keep: keep exit: (cli exitCodeFor: response) response: response
]

{ #category : 'fresh' }
StlCmdTestRun >> loadAndRunIn: temp [
	"The steps after the start: the package list before the load (only without targets), the load, the targets, the
	run. A failing step signals an StlError, which ends the run with info merged into its answer."
	| before loadResponse resolved response |
	before := targets ifEmpty: [ self packageNamesIn: temp ] ifNotEmpty: [ nil ].
	loadResponse := cli
		callTarget: temp
		command: 'load.baseline'
		args: self loadArgs
		timeoutMs: (self class loadTimeoutMs: loadTimeout).
	info at: 'load' put: (self class dig: #( 'result' 'loaded' ) in: loadResponse).
	(self class loadProblem: baseline response: loadResponse) ifNotNil: [ :problem | self loadFailed: problem response: loadResponse ].
	resolved := before
		ifNil: [ self resolve: targets in: temp ]
		ifNotNil: [ self defaultTargetsIn: temp before: before load: loadResponse ].
	response := self runTests: resolved first in: temp.
	self complete: response resolved: resolved.
	^ response
]

{ #category : 'fresh' }
StlCmdTestRun >> loadArgs [
	| m |
	m := OrderedDictionary new.
	m at: 'name' put: baseline.
	m at: 'repository' put: repository.
	m at: 'groups' put: groups asArray.
	self put: 'timeout' value: loadTimeout in: m.
	^ m
]

{ #category : 'fresh' }
StlCmdTestRun >> loadFailed: aProblem response: aLoadResponse [
	"Exit 6 with load_failed; the image's error, when there is one, under load_error."
	| extra |
	extra := OrderedDictionary new.
	(self class at: 'error' in: aLoadResponse) ifNotNil: [ :e | extra at: 'load_error' put: e ].
	^ StlError code: 'load_failed' message: aProblem exit: 6 extra: extra
]

{ #category : 'fresh' }
StlCmdTestRun >> defaultTargetsIn: temp before: before load: aLoadResponse [
	"Without targets: the test packages of the group Tests, else the -Tests packages the load added."
	| after added testsGroup found |
	after := self packageNamesIn: temp.
	added := after reject: [ :p | before includes: p ].
	testsGroup := self class dig: #( 'result' 'loaded' 'tests_group' ) in: aLoadResponse.
	found := self class defaultTargets: testsGroup added: added.
	found first ifEmpty: [
		StlError code: 'no_tests_matched' message: (self class noDefaultTargetsMessage: testsGroup) exit: 1 ].
	info at: 'targets_from' put: found second.
	^ { found first. OrderedDictionary new }
]

{ #category : 'fresh' }
StlCmdTestRun >> packageNamesIn: temp [
	"testrun::package_names: all packages of the image, sorted bytewise."
	| response names |
	response := cli
		callTarget: temp
		command: 'find.package'
		args: (OrderedDictionary new at: 'pattern' put: '*'; at: 'limit' put: 1000000; yourself)
		timeoutMs: 60000.
	(self class isOk: response) ifFalse: [
		StlError code: 'packages_unavailable' message: 'Listing the packages failed: ' , (self class errorMessageOf: response) exit: 1 ].
	names := ((self class arrayOrEmpty: (self class dig: #( 'result' 'packages' ) in: response))
		collect: [ :p | self class at: 'name' in: p ]) select: [ :n | n isString ].
	^ (names asSortedCollection: [ :a :b | (StlTonel before: b than: a) not ]) asArray
]

{ #category : 'fresh' }
StlCmdTestRun >> end: temp keep: keepIt exit: anInteger response: aResponse [
	"testrun::end: mark the instance kept, or stop it and delete its files; then print, log and exit. Once a kept
	instance is marked, a late cancel leaves it alone."
	finishing := true.
	keepIt
		ifTrue: [
			cleanUpOnCancel := false.
			temp mark: 'kept' value: true ]
		ifFalse: [ self stopAndRemove: temp ].
	^ cli finish: aResponse exit: anInteger
]

{ #category : 'fresh' }
StlCmdTestRun >> stopAndRemove: temp [
	StlLifecycle stopQuiet: temp cli: cli.
	temp removeFiles
]
