"
Child processes of the control image, through /bin/sh (libc system()) and one perl process (launchScript, with
/usr/bin/perl, which macOS and the usual Linux systems have) that does the detaching and the waiting.

system() blocks the whole VM until the shell returns, so every command here puts the real work in the background
and returns at once; the waiting is done by polling files with a Delay, which keeps the image serving other
launchers. Children get exactly the environment they are given (env -i), stdin /dev/null, and their output in a file.

What Rust's Command gives a child, and the control image's fork through system() would not (launchScript forks and
execs the program in the child, so the pid it reports is the program's):
- only the descriptors 0-2: Pharo opens its sockets and files without FD_CLOEXEC, so a child would inherit the
  control image's listening socket, launcher connections, changes and sources files;
- the caller's umask (the control image runs with 077);
- its own process group. For a work image that is Rust's platform::detach (process_group(0)). For a child that Rust
  leaves in the CLI's group (run's VM, init's curl, bash, VMs, the version probe) it is the stand-in for that group:
  the control image runs in its own session, so the terminal's Ctrl-C never reaches it; a cancelled request sends
  SIGINT to the child's group instead (StlChild>>cancel), as the terminal does to Rust's children.
Without /usr/bin/perl no child starts (spawn_failed).
"
Class {
	#name : 'StlProcess',
	#superclass : 'Object',
	#classVars : [
		'Counter'
	],
	#package : 'StLiveControl'
}

{ #category : 'quoting' }
StlProcess class >> quote: aString [
	"One shell word: single quotes, with ' written as '\''."
	^ String streamContents: [ :s |
		s nextPut: $'.
		aString do: [ :c | c = $' ifTrue: [ s nextPutAll: '''\''''' ] ifFalse: [ s nextPut: c ] ].
		s nextPut: $' ]
]

{ #category : 'quoting' }
StlProcess class >> commandLine: argv env: envDict [
	"exec env -i K=V ... ARGV (envDict nil: the control image's own environment)."
	^ String streamContents: [ :s |
		s nextPutAll: 'exec'.
		envDict ifNotNil: [
			s nextPutAll: ' /usr/bin/env -i'.
			envDict keysAndValuesDo: [ :k :v | s space; nextPutAll: (self quote: k , '=' , v) ] ].
		argv do: [ :a | s space; nextPutAll: (self quote: a) ] ]
]

{ #category : 'detaching' }
StlProcess class >> perl [
	^ '/usr/bin/perl'
]

{ #category : 'detaching' }
StlProcess class >> launchScript [
	"perl -e SCRIPT MODE PIDFILE STATUSFILE DONEFILE CANCELFILE OUT STDERR UMASK CWD N K=V*N PROGRAM ARGS...: one
	process for every step (a chain of sh, env and mv would cost 2-5 ms each). It closes every descriptor above 2 and
	forks. The child: its own group, the directory CWD ('-': a removed one, as the caller's was: a fresh directory with a
	random name in the private scratch directory, removed at once), stdin /dev/null,
	stdout appended to OUT (opened with the control image's umask, as the shell's >> did), then the caller's UMASK
	('-': keep), stderr to STDERR ('-': with stdout; created or truncated), SIGINT, SIGQUIT and SIGPIPE at their
	defaults, exactly the N variables (N < 0: the control image's environment), exec PROGRAM (same pid; 127 when it
	cannot). The parent writes the pid (PIDFILE.tmp, renamed), and in MODE W waits: DONEFILE at the reap,
	the status as the shell gives it (128+n for a signal) into STATUSFILE (renamed into place), and when CANCELFILE
	exists it removes the files itself. MODE D (detached) ends after the pid: init adopts the child."
	^ 'my ($m, $pf, $sf, $df, $cf, $o, $e, $u, $w, $n) = splice(@ARGV, 0, 10); my @env = splice(@ARGV, 0, $n < 0 ? 0 : $n); '
		, 'my $d; my @f = opendir($d, -d "/proc/self/fd" ? "/proc/self/fd" : "/dev/fd") ? grep { /^\d+$/ && $_ > 2 } readdir($d) : (3 .. 1023); '
		, 'closedir($d) if $d; for (@f) { if (open(my $h, "<&=", $_)) { close $h } } '
		, 'my $c = fork; exit 1 unless defined $c; '
		, 'if ($c == 0) { setpgrp(0, 0); '
		, 'if ($w eq "-") { my ($b) = $pf =~ m{^(.*)/}; for (1 .. 50) { my $t = "$b/nocwd-$$-" . int(rand(1e9)); if (mkdir($t, 0700)) { chdir($t) and rmdir($t); last } } } else { chdir($w) } '
		, 'open(STDIN, "<", "/dev/null"); open(STDOUT, ">>", $o) or exit 1; open(STDERR, ">&", \*STDOUT); '
		, 'umask(oct $u) if $u ne "-"; if ($e ne "-") { open(STDERR, ">", $e) or exit 1 } '
		, '$SIG{INT} = $SIG{QUIT} = $SIG{PIPE} = "DEFAULT"; '
		, 'if ($n >= 0) { %ENV = (); for (@env) { my ($k, $v) = split /=/, $_, 2; $ENV{$k} = $v } } '
		, 'exec { $ARGV[0] } @ARGV; exit 127 } '
		, 'if (open(my $p, ">", "$pf.tmp")) { print $p "$c\n"; close $p; rename("$pf.tmp", $pf) } '
		, 'exit 0 if $m eq "D"; waitpid($c, 0); my $s = ($? & 127) ? 128 + ($? & 127) : $? >> 8; '
		, 'if (open(my $x, ">", $df)) { close $x } '
		, 'if (open(my $y, ">", "$sf.tmp")) { print $y "$s\n"; close $y; rename("$sf.tmp", $sf) } '
		, 'unlink($pf, $df, $sf, $cf) if -e $cf'
]

{ #category : 'detaching' }
StlProcess class >> launch: aMode argv: argv env: envDict cwd: aDirectory output: anOutPath stderr: aStderrPathOrNil pidFile: aPidFile statusFile: aStatusFile doneFile: aDoneFile cancelFile: aCancelFile [
	"Start launchScript in the background (system() returns at once)."
	| words cwdWord |
	self perl asFileReference isFile ifFalse: [
		self cannotStart: argv because: self perl , ' is missing (stlive starts processes through perl)' ].
	cwdWord := (aDirectory notNil and: [ aDirectory asString = StlConnection missingCwd ])
		ifTrue: [ '-' ]
		ifFalse: [ (aDirectory ifNil: [ '/' ]) asString ].
	words := OrderedCollection new.
	words add: self perl; add: '-e'; add: self launchScript; add: aMode; add: aPidFile fullName;
		add: (aStatusFile ifNil: [ '-' ] ifNotNil: [ :f | f fullName ]);
		add: (aDoneFile ifNil: [ '-' ] ifNotNil: [ :f | f fullName ]);
		add: (aCancelFile ifNil: [ '-' ] ifNotNil: [ :f | f fullName ]);
		add: anOutPath asString;
		add: (aStderrPathOrNil ifNil: [ '-' ] ifNotNil: [ :p | p asString ]);
		add: '0' , (StlFiles umask printStringBase: 8);
		add: cwdWord.
	envDict
		ifNil: [ words add: '-1' ]
		ifNotNil: [
			words add: envDict size printString.
			envDict keysAndValuesDo: [ :k :v | words add: k , '=' , v ] ].
	words addAll: argv.
	self system: (self commandLine: words env: nil) , ' </dev/null >/dev/null 2>&1 &'
]

{ #category : 'environment' }
StlProcess class >> childEnvironment: aDictionary [
	"The launcher's environment as Rust's children get it: without the two variables the launcher adds for the
	control image (STL_UMASK, STL_CLIENT_PID)."
	| env |
	env := OrderedDictionary new.
	aDictionary keysAndValuesDo: [ :k :v |
		(#( 'STL_UMASK' 'STL_CLIENT_PID' ) includes: k) ifFalse: [ env at: k put: v ] ].
	^ env
]

{ #category : 'private' }
StlProcess class >> scratchDir [
	| dir |
	dir := (StlControl current ifNotNil: [ :c | c home ] ifNil: [ FileLocator temp asFileReference ]) / 'proc'.
	dir ensureCreateDirectory.
	^ dir
]

{ #category : 'private' }
StlProcess class >> nextId [
	Counter := (Counter ifNil: [ 0 ]) + 1.
	^ ([ LibC uniqueInstance getpid ] on: Error do: [ :e | 0 ]) printString , '-' , Counter printString , '-'
		, Time millisecondClockValue printString
]

{ #category : 'private' }
StlProcess class >> system: aCommand [
	^ LibC runCommand: aCommand
]

{ #category : 'private' }
StlProcess class >> waitFor: aFileReference timeoutMs: ms [
	"Poll until the file exists; true when it does. Every millisecond for the first 50 ms (a child's pid file comes
	within a few), then every 5 ms."
	| start deadline |
	start := Time millisecondClockValue.
	deadline := start + ms.
	[ aFileReference exists ] whileFalse: [
		| now |
		now := Time millisecondClockValue.
		now > deadline ifTrue: [ ^ false ].
		(Delay forMilliseconds: (now - start < 50 ifTrue: [ 1 ] ifFalse: [ 5 ])) wait ].
	^ true
]

{ #category : 'private' }
StlProcess class >> readInteger: aFileReference [
	^ [ | t | t := aFileReference contents stlTrim. t isAllDigits ifTrue: [ t asInteger ] ifFalse: [ nil ] ] on: Error do: [ :e | nil ]
]

{ #category : 'spawning' }
StlProcess class >> spawn: argv env: envDict cwd: aDirectory output: aLogPath [
	"Start a detached child (stdin /dev/null, stdout and stderr appended to aLogPath, or /dev/null when nil) and
	answer its pid. The child is not waited for: when it ends, init adopts it (the launch script is gone).
	It runs in its own process group, as platform::detach does."
	| pidFile |
	pidFile := self scratchDir / (self nextId , '.pid').
	self launch: 'D' argv: argv env: envDict cwd: aDirectory output: (aLogPath ifNil: [ '/dev/null' ]) stderr: nil
		pidFile: pidFile statusFile: nil doneFile: nil cancelFile: nil.
	^ [ self pidFrom: pidFile argv: argv ] ensure: [ pidFile ensureDelete ]
]

{ #category : 'running' }
StlProcess class >> start: argv env: envDict cwd: aDirectory output: aPath [
	^ self start: argv env: envDict cwd: aDirectory output: aPath stderr: nil
]

{ #category : 'running' }
StlProcess class >> start: argv env: envDict cwd: aDirectory output: aPath stderr: aStderrPathOrNil [
	"Start a child whose exit is to be waited for: answers an StlChild (pid, exit status when done). Its stdout (and
	its stderr, unless aStderrPathOrNil names another file) is appended to aPath.
	The launch script starts the child, writes its pid, waits for it, marks the reap at once (ID.done: StlChild>>kill
	must not hit a reused pid) and writes the status. When the request was cancelled meanwhile (ID.cancel), it then
	removes the files itself."
	| id pidFile statusFile |
	id := self nextId.
	pidFile := self scratchDir / (id , '.pid').
	statusFile := self scratchDir / (id , '.status').
	self launch: 'W' argv: argv env: envDict cwd: aDirectory output: (aPath ifNil: [ '/dev/null' ]) stderr: aStderrPathOrNil
		pidFile: pidFile statusFile: statusFile doneFile: self scratchDir / (id , '.done')
		cancelFile: self scratchDir / (id , '.cancel').
	^ StlChild pid: (self pidFrom: pidFile argv: argv) statusFile: statusFile pidFile: pidFile
]

{ #category : 'spawning' }
StlProcess class >> pidFrom: aPidFile argv: argv [
	"The pid the launch script writes, which it does within milliseconds; spawn_failed when none comes within 5 s."
	(self waitFor: aPidFile timeoutMs: 5000) ifFalse: [ self cannotStart: argv because: nil ].
	^ (self readInteger: aPidFile) ifNil: [ self cannotStart: argv because: nil ]
]

{ #category : 'spawning' }
StlProcess class >> cannotStart: argv because: aReasonOrNil [
	^ StlError
		code: 'spawn_failed'
		message: 'Cannot start ' , argv first , (aReasonOrNil ifNil: [ '' ] ifNotNil: [ :r | ': ' , r ])
		exit: 3
]

{ #category : 'running' }
StlProcess class >> run: argv env: envDict cwd: aDirectory output: aPath timeoutMs: ms [
	^ self run: argv env: envDict cwd: aDirectory output: aPath stderr: nil timeoutMs: ms
]

{ #category : 'running' }
StlProcess class >> run: argv env: envDict cwd: aDirectory output: aPath stderr: aStderrPathOrNil timeoutMs: ms [
	"Run a child to its end and answer its exit code; nil when it was killed after ms milliseconds. When the waiting
	process is terminated (a cancelled request), the child's group gets SIGINT, as Rust's children in the terminal's
	process group get it from Ctrl-C."
	| child |
	child := self start: argv env: envDict cwd: aDirectory output: aPath stderr: aStderrPathOrNil.
	^ [ (child waitMs: ms)
		ifTrue: [ child exitCodeAndCleanUp ]
		ifFalse: [
			child kill.
			child waitMs: 10000.
			child cleanUp.
			nil ] ]
		ifCurtailed: [ child cancel ]
]

{ #category : 'running' }
StlProcess class >> outputOf: argv env: envDict timeoutMs: ms [
	"stdout and stderr of a short command as text, or nil when it did not finish in time."
	| out code text |
	out := self scratchDir / (self nextId , '.out').
	^ [ code := self run: argv env: envDict cwd: nil output: out fullName timeoutMs: ms.
	text := (StlFiles readText: out) ifNil: [ '' ].
	code ifNil: [ nil ] ifNotNil: [ text ] ] ensure: [ out ensureDelete ]
]

{ #category : 'running' }
StlProcess class >> stdoutOf: argv env: envDict cwd: aDirectory timeoutMs: ms [
	"Command::output with stderr to /dev/null: stdout decoded like String::from_utf8_lossy; nil when it did not finish
	in time (it is killed then)."
	| out code bytes |
	out := self scratchDir / (self nextId , '.out').
	^ [ code := self
		run: argv
		env: envDict
		cwd: aDirectory
		output: out fullName
		stderr: '/dev/null'
		timeoutMs: ms.
	bytes := [ out binaryReadStreamDo: [ :s | s upToEnd ] ] on: Error do: [ :e | #[] ].
	code ifNil: [ nil ] ifNotNil: [ StlUtf8 decodeLossy: bytes ] ] ensure: [ out ensureDelete ]
]

{ #category : 'running' }
StlProcess class >> runInBackground: argv [
	"Like runQuick:, for a command that may take seconds (cp of an image to a file system without clones): the
	image keeps serving while it runs. Answers {exit code. its stdout and stderr as text}; a cancel kills it."
	| out code text |
	out := self scratchDir / (self nextId , '.out').
	^ [ code := self run: argv env: nil cwd: nil output: out fullName timeoutMs: 24 * 3600 * 1000.
	text := (StlFiles readText: out) ifNil: [ '' ].
	{ code ifNil: [ -1 ]. text } ] ensure: [ out ensureDelete ]
]

{ #category : 'running' }
StlProcess class >> runQuick: argv [
	"A command that ends within milliseconds (ln -s): run in the foreground, answer its exit code."
	^ ((self system: ((self commandLine: argv env: nil) allButFirst: 5)) >> 8) bitAnd: 255
]
