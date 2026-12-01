# nu-version: 0.117.0
#
# Completions for cmake. One `cmake` extern with no declared flags hands the whole command line to
# `nu-complete cmake`, which works out the mode (configure, `--build`, `--install`, `--open`,
# `--workflow`, `-E` or `-P`) from the words before the cursor and completes
#   - options, read from cmake's own help for that mode,
#   - generators, presets, build targets, configurations, install components, `-E` commands and
#     `--help-*` keywords,
#   - `-D`/`-U` cache variables (the build tree's CMakeCache.txt, the project's `option()`s and
#     common CMAKE_* variables) and their values (ON/OFF, build types, STRINGS lists).
# Declaring no flags means nushell passes every argument to cmake exactly as typed.

const CMAKE_MODES = [--build --install --open --workflow -E -P]
const CMAKE_TREE_MODES = [--build --install --open]
const CMAKE_DEFAULT_CONFIGS = [Debug Release RelWithDebInfo MinSizeRel]
const CMAKE_HELP_LISTS = {
  --help-command: command
  --help-diagnostic: diagnostic
  --help-manual: manual
  --help-module: module
  --help-policy: policy
  --help-property: property
  --help-variable: variable
}
const CMAKE_WARNING_FLAGS = [
  [value description];
  [-Wdev 'Enable developer warnings.']
  [-Wno-dev 'Suppress developer warnings.']
  [-Werror=dev 'Make developer warnings errors.']
  [-Wno-error=dev 'Make developer warnings not errors.']
  [-Wdeprecated 'Enable deprecated functionality warnings.']
  [-Wno-deprecated 'Suppress deprecated functionality warnings.']
  [-Werror=deprecated 'Make deprecated functionality warnings errors.']
  [-Wno-error=deprecated 'Make deprecated functionality warnings not errors.']
]
const CMAKE_COMMON_VARIABLES = [
  [name type help];
  [BUILD_SHARED_LIBS BOOL 'Build shared libraries by default.']
  [CMAKE_BUILD_TYPE STRING 'Build type of a single-configuration generator.']
  [CMAKE_COLOR_DIAGNOSTICS BOOL 'Colour diagnostics of the build tool and compilers.']
  [CMAKE_CONFIGURATION_TYPES STRING 'Configurations of a multi-configuration generator.']
  [CMAKE_C_COMPILER FILEPATH 'C compiler.']
  [CMAKE_C_COMPILER_LAUNCHER STRING 'Launcher for the C compiler, such as ccache.']
  [CMAKE_C_FLAGS STRING 'Flags for the C compiler.']
  [CMAKE_CXX_COMPILER FILEPATH 'C++ compiler.']
  [CMAKE_CXX_COMPILER_LAUNCHER STRING 'Launcher for the C++ compiler, such as ccache.']
  [CMAKE_CXX_FLAGS STRING 'Flags for the C++ compiler.']
  [CMAKE_CXX_STANDARD STRING 'C++ standard.']
  [CMAKE_EXPORT_COMPILE_COMMANDS BOOL 'Write compile_commands.json.']
  [CMAKE_FIND_DEBUG_MODE BOOL 'Print find_* search details.']
  [CMAKE_INSTALL_PREFIX PATH 'Install directory.']
  [CMAKE_INTERPROCEDURAL_OPTIMIZATION BOOL 'Enable link-time optimisation.']
  [CMAKE_MESSAGE_LOG_LEVEL STRING 'Verbosity of message().']
  [CMAKE_OSX_ARCHITECTURES STRING 'Target architectures on Apple platforms.']
  [CMAKE_OSX_DEPLOYMENT_TARGET STRING 'Minimum macOS version.']
  [CMAKE_POSITION_INDEPENDENT_CODE BOOL 'Build position-independent code.']
  [CMAKE_PREFIX_PATH PATH 'Directories searched by find_package and the other find_* commands.']
  [CMAKE_TOOLCHAIN_FILE FILEPATH 'Toolchain file.']
  [CMAKE_UNITY_BUILD BOOL 'Build targets as unity builds.']
  [CMAKE_VERBOSE_MAKEFILE BOOL 'Show the full commands while building.']
]
const CMAKE_VALUES = {
  BOOL: [ON OFF]
  CMAKE_CXX_STANDARD: ['11' '14' '17' '20' '23' '26']
  CMAKE_MESSAGE_LOG_LEVEL: [ERROR WARNING NOTICE STATUS VERBOSE DEBUG TRACE]
  CMAKE_OSX_ARCHITECTURES: [arm64 x86_64 'arm64;x86_64']
}
# Option values that are not listed in the help placeholder.
const CMAKE_OPTION_VALUES = {
  --list-presets: [all configure build test package workflow]
  --loglevel: [ERROR WARNING NOTICE STATUS VERBOSE DEBUG TRACE]
  --profiling-format: [google-trace]
}

# Run cmake and return the lines it printed on stdout and stderr; empty when cmake cannot run. Help
# and usage go to either stream depending on the mode, and some modes exit non-zero after them.
def cmake-lines [...args: string]: nothing -> list<string> {
  let result = try { '' | ^cmake ...$args | complete } catch { return [] }
  $result.stdout + $result.stderr | lines
}

# A word from `place.command` with its surrounding quotes removed (`"my dir"`).
def cmake-unquote []: string -> string {
  let word = $in
  let quoted = ($word | str length) >= 2 and (['"' "'" '`'] | any {|q| $word starts-with $q and $word ends-with $q })
  if $quoted { $word | str substring 1..-2 } else { $word }
}

# A completion value as Nu source: bare when it is a plain word, quoted otherwise.
def cmake-quote []: string -> string {
  let value = $in
  if $value =~ '^[\w./+@%-]+$' { $value } else { $value | to nuon }
}

# The first sentence of a help description, with the line breaks of the help text collapsed.
def cmake-first-sentence []: string -> string {
  let text = $in | str replace -a -r '\s+' ' ' | str trim
  $text | parse -r '^(?<sentence>.*?\.)(?:\s|$)' | get -o 0.sentence | default $text
}

# Options of a mode, read from its help: each flag of an entry (`-t`, `--target`), whether it takes
# a separate value, the value placeholder, the choices the placeholder lists (`<human|json-v1>`)
# and the first sentence of the description.
def cmake-options [mode: string]: nothing -> list<record> {
  let help_args = if $mode in [configure --open] { [--help] } else { [$mode] }
  mut entries = []
  for line in (cmake-lines ...$help_args) {
    let entry = $line | parse -r '^  (?<key>-\S.*?)(?:\s*= (?<desc>.*))?$' | get -o 0
    if $entry != null {
      $entries = $entries | append {key: ($entry.key | str trim), desc: ($entry.desc? | default '')}
    } else if ($entries | is-not-empty) and $line =~ '^\S' {
      # The option list ended (the generators follow it in `cmake --help`).
      break
    } else if ($entries | is-not-empty) and $line =~ '^\s{3,}\S' {
      let last = ($entries | length) - 1
      let more = $line | str trim | str replace -r '^= ' ''
      $entries = $entries | update $last {|e| $e | update desc $"($e.desc) ($more)" }
    }
  }
  let rows = $entries | each {|e| cmake-option-rows $e.key ($e.desc | cmake-first-sentence) } | flatten
  let rows = if $mode == configure {
    $rows | append ($CMAKE_WARNING_FLAGS | each {|w| {name: $w.value, takes_value: false, placeholder: null, choices: [], description: $w.description} })
  } else { $rows }
  # `--preset` and `--preset=<preset>` are one option; complete the spaced form.
  let names = $rows | get name
  $rows | where {|r| not ($r.name ends-with '=' and ($r.name | str substring ..-2) in $names) }
}

# Rows for the flags of one help entry, such as `-t <tgt>..., --target <tgt>...`.
def cmake-option-rows [key: string, description: string]: nothing -> list<record> {
  mut rows = []
  for token in ($key | split row -r '[,\s]+' | where {|t| $t != '' }) {
    if ($token starts-with '-') {
      let name = $token | str replace -a -r '\[[^\]]*\]' '' | str replace -r '[<{].*$' ''
      let choices = $token | parse -r '[<{](?<list>[^>}]*\|[^>}]*)[>}]' | get -o 0.list
      let choices = if $choices == null { [] } else { $choices | split row '|' }
      # `-W<category>` is completed from CMAKE_WARNING_FLAGS; `-help`, `-usage` and `-version`
      # repeat their `--` forms.
      if $name != '' and not ($name starts-with '-W') and $name !~ '^-[a-z]{3,}' {
        $rows = $rows | append {name: $name, takes_value: false, placeholder: null, choices: $choices, description: $description}
      }
    } else if ($token starts-with '<') and ($rows | is-not-empty) {
      let last = ($rows | length) - 1
      $rows = $rows | update $last {|r| $r | update takes_value true | update placeholder $token }
    }
  }
  $rows | uniq-by name
}

# The value of an option among `words`, given separately (`-B build`) or attached (`-Bbuild`).
def cmake-option-value [words: list<string>, flag: string]: nothing -> any {
  for item in ($words | enumerate) {
    if $item.item == $flag {
      return ($words | get -o ($item.index + 1))
    }
    if ($item.item starts-with $flag) and ($item.item | str length) > ($flag | str length) {
      return ($item.item | str substring ($flag | str length)..)
    }
  }
  null
}

# Arguments among `words` that are not options or option values.
def cmake-positionals [words: list<string>, options: list<record>]: nothing -> list<string> {
  let valued = $options | where takes_value | get name | append [-D -U]
  mut skip_next = false
  mut found = []
  for word in $words {
    if $skip_next {
      $skip_next = false
    } else if $word in $valued {
      $skip_next = true
    } else if not ($word starts-with '-') {
      $found = $found | append $word
    }
  }
  $found
}

def cmake-is-build-tree []: string -> bool {
  $in | path join CMakeCache.txt | path exists
}

# The build tree and source tree that a command line refers to; the build tree is null when it
# does not exist yet.
def cmake-trees [mode: string, words: list<string>, options: list<record>]: nothing -> record {
  let expand = {|dir| if $dir == null { null } else { $dir | path expand } }
  let build = if $mode in $CMAKE_TREE_MODES {
    do $expand (cmake-option-value $words $mode)
  } else {
    let positionals = cmake-positionals $words $options | each {|p| $p | path expand }
    let explicit = do $expand (cmake-option-value $words '-B')
    if $explicit != null {
      $explicit
    } else {
      $positionals | append $env.PWD | where {|dir| $dir | cmake-is-build-tree } | get -o 0
    }
  }
  let build = if $build != null and ($build | cmake-is-build-tree) { $build } else { null }
  let cached_source = if $build == null { null } else {
    open --raw ($build | path join CMakeCache.txt) | parse -r '(?m)^CMAKE_HOME_DIRECTORY:INTERNAL=(?<dir>.*)$' | get -o 0.dir
  }
  let positional_source = if $mode == configure {
    cmake-positionals $words $options | each {|p| $p | path expand } | where {|dir| $dir | path join CMakeLists.txt | path exists } | get -o 0
  }
  let source = [(do $expand (cmake-option-value $words '-S')) $positional_source $cached_source $env.PWD] | compact | first
  {build: $build, source: $source}
}

# Entries of a build tree's CMakeCache.txt with their help text and properties
# (`advanced`, `strings`).
def cmake-cache [build: any]: nothing -> list<record> {
  if $build == null { return [] }
  mut help = []
  mut entries = []
  for line in (open --raw ($build | path join CMakeCache.txt) | lines) {
    if ($line starts-with '//') {
      $help = $help | append ($line | str substring 2..)
    } else {
      let entry = $line | parse -r '^(?<name>[^#:=]+):(?<type>[A-Z]+)=(?<value>.*)$' | get -o 0
      if $entry != null {
        $entries = $entries | append ($entry | insert help ($help | str join ' '))
      }
      $help = []
    }
  }
  let properties = $entries | where type == INTERNAL | where name =~ '-(ADVANCED|STRINGS)$'
  let strings = $properties | where name ends-with '-STRINGS' | reduce -f {} {|p, acc| $acc | upsert ($p.name | str replace -r '-STRINGS$' '') ($p.value | split row ';') }
  let advanced = $properties | where name ends-with '-ADVANCED' | where value == '1' | get name | str replace -r '-ADVANCED$' ''
  $entries | where type not-in [INTERNAL STATIC] | each {|e|
    $e | insert strings ($strings | get -o $e.name | default []) | insert advanced ($e.name in $advanced)
  }
}

# Cache variables a project declares (`option()`, `cmake_dependent_option()`, `set(... CACHE ...)`)
# in the CMakeLists.txt files and cmake/ modules near the top of its source tree.
def cmake-project-variables [source: string]: nothing -> list<record> {
  let files = [CMakeLists.txt */CMakeLists.txt cmake/*.cmake] | each {|pattern|
    try { glob ($source | path join $pattern) } catch { [] }
  } | flatten
  let text = $files | each {|f| try { open --raw $f } catch { '' } } | str join "\n"
  let options = $text | parse -r '(?i)\b(?:cmake_dependent_)?option\(\s*(?<name>\w+)\s+"(?<help>[^"]*)"' | insert type BOOL
  let cached = $text | parse -r '(?i)\bset\(\s*(?<name>\w+)\s[^()]*?\bCACHE\s+(?<type>\w+)(?:\s+FORCE)?\s+"(?<help>[^"]*)"' | update type { str uppercase }
  let strings = $text | parse -r '(?i)\bset_property\(\s*CACHE\s+(?<name>\w+)\s+PROPERTY\s+STRINGS\s+(?<list>[^)]*)\)' | each {|s|
    {name: $s.name, strings: ($s.list | split row -r '[\s;]+' | str trim -c '"' | where {|v| $v != '' })}
  }
  $options | append $cached | select name type help | uniq-by name | each {|v|
    $v | insert strings ($strings | where name == $v.name | get -o 0.strings | default [])
  }
}

# Variables for `-D` and `-U`: the build tree's cache first, then the project's declarations, then
# common CMAKE_* variables.
def cmake-variables [trees: record]: nothing -> list<record> {
  let cache = cmake-cache $trees.build | insert source cache
  let project = cmake-project-variables $trees.source | insert source project | insert value null | insert advanced false
  let common = $CMAKE_COMMON_VARIABLES | insert source common | insert value null | insert advanced false | insert strings []
  let known = $cache | get name
  let project = $project | where name not-in $known
  let known = $known | append ($project | get name)
  $cache | where advanced == false | append $project | append ($common | where name not-in $known) | append ($cache | where advanced)
}

def cmake-variable-row [prefix: string, suffix: string]: record -> record {
  let variable = $in
  let current = if $variable.value == null { '' } else { $" = ($variable.value)" }
  {
    value: $"($prefix)($variable.name)($suffix)"
    description: $"($variable.type)($current) · ($variable.help | cmake-first-sentence)"
    append_whitespace: ($suffix == '')
  }
}

def cmake-configs [trees: record]: nothing -> list<string> {
  let types = cmake-cache $trees.build | where name == CMAKE_CONFIGURATION_TYPES | get -o 0.value
  if $types == null or $types == '' { $CMAKE_DEFAULT_CONFIGS } else { $types | split row ';' }
}

# Completions for the value of `-D NAME=` (or `-DNAME:TYPE=`) typed so far.
def cmake-define-values [prefix: string, text: string, trees: record]: nothing -> list<record> {
  let name = $text | str replace -r '[:=].*$' ''
  let typed = $text | str replace -r '=.*$' '='
  let variable = cmake-variables $trees | where name == $name | get -o 0
  let values = if $variable == null { [] } else if ($variable.strings | is-not-empty) {
    $variable.strings
  } else if $name == CMAKE_BUILD_TYPE {
    cmake-configs $trees
  } else {
    $CMAKE_VALUES | get -o $name | default ($CMAKE_VALUES | get -o $variable.type) | default []
  }
  $values | each {|v| {value: $"($prefix)($typed)($v)"} }
}

# Completions for `-D` and `-U` arguments: a variable name, or a value after `NAME=`.
def cmake-define [flag: string, prefix: string, text: string, trees: record]: nothing -> any {
  if $flag == '-D' and ($text | str contains '=') {
    return (cmake-define-values $prefix $text $trees)
  }
  let suffix = if $flag == '-D' { '=' } else { '' }
  let variables = cmake-variables $trees
  let variables = if $flag == '-U' { $variables | where source == cache } else { $variables }
  {options: {sort: false}, completions: ($variables | each { cmake-variable-row $prefix $suffix })}
}

def cmake-generators []: nothing -> list<record> {
  mut generators = []
  mut started = false
  for line in (cmake-lines '--help') {
    if not $started {
      $started = $line starts-with 'The following generators'
      continue
    }
    let entry = $line | parse -r '^(?<mark>[* ]) (?<name>\S.*?)(?:\s*= (?<desc>.*))?$' | get -o 0
    if $entry != null {
      $generators = $generators | append {name: $entry.name, default: ($entry.mark == '*'), desc: ($entry.desc? | default '')}
    } else if ($generators | is-not-empty) and $line =~ '^\s{3,}\S' {
      let last = ($generators | length) - 1
      let more = $line | str trim | str replace -r '^= ' ''
      $generators = $generators | update $last {|g| $g | update desc $"($g.desc) ($more)" }
    }
  }
  $generators | each {|g|
    let desc = $g.desc | str replace -a -r '\s+' ' ' | str trim
    {
      value: ($g.name | cmake-quote)
      display_override: $g.name
      description: (if $g.default { $"\(default\) ($desc)" } else { $desc })
    }
  }
}

def cmake-presets [kind: string, source: string]: nothing -> list<record> {
  let lines = do { cd $source; cmake-lines $"--list-presets=($kind)" }
  $lines | parse -r '^\s+"(?<value>[^"]+)"(?:\s+-\s+(?<description>.*))?$' | each {|p|
    {value: ($p.value | cmake-quote), display_override: $p.value, description: ($p.description? | default '')}
  }
}

# Targets of a build tree, from the per-target directories CMake records at generation.
def cmake-targets [build: any]: nothing -> list<record> {
  if $build == null { return [] }
  let file = $build | path join CMakeFiles TargetDirectories.txt
  let targets = if ($file | path exists) {
    open --raw $file | lines | where {|l| $l ends-with '.dir' } | each {|dir|
      let parent = $dir | path dirname | path dirname
      let relative = try { $parent | path relative-to $build } catch { $parent }
      {value: ($dir | path basename | str replace -r '\.dir$' ''), description: (if $relative == '' { '' } else { $relative })}
    }
  } else { [] }
  [{value: all, description: 'Default targets'} {value: clean, description: 'Remove build outputs'}] | append $targets | uniq-by value
}

def cmake-components [build: any]: nothing -> list<string> {
  if $build == null { return [] }
  let scripts = try { glob ($build | path join '**/cmake_install.cmake') --depth 4 --exclude ['**/CMakeFiles/**'] } catch { [] }
  $scripts | each {|f| open --raw $f | parse -r 'CMAKE_INSTALL_COMPONENT STREQUAL "(?<name>[^"]+)"' | get name } | flatten | uniq
}

def cmake-e-commands []: nothing -> list<record> {
  mut commands = []
  for line in (cmake-lines '-E') {
    let entry = $line | parse -r '^  (?<name>[a-z][a-z0-9_]*)\b(?<rest>.*)$' | get -o 0
    if $entry != null {
      let desc = $entry.rest | parse -r '\s{2,}- (?<desc>.*)$' | get -o 0.desc | default ''
      $commands = $commands | append {value: $entry.name, description: $desc}
    } else if ($commands | is-not-empty) and ($commands | last | get description) == '' {
      let desc = $line | parse -r '^\s{3,}- (?<desc>.*)$' | get -o 0.desc
      if $desc != null {
        $commands = $commands | update (($commands | length) - 1) {|c| $c | update description $desc }
      }
    }
  }
  $commands
}

def cmake-build-trees []: nothing -> list<record> {
  let candidates = try { glob '{*,*/*}/CMakeCache.txt' --depth 2 } catch { [] }
  $candidates | each {|f| $f | path dirname | path relative-to $env.PWD } | each {|dir|
    {value: ($dir | cmake-quote), display_override: $dir, description: 'Build tree'}
  }
}

# Completions for the value of option `flag`. Null means "complete paths".
def cmake-option-values [mode: string, flag: string, before: list<string>, options: list<record>]: nothing -> any {
  let trees = cmake-trees $mode $before $options
  let option = $options | where name in [$flag $"($flag)="] | get -o 0
  match $flag {
    '-D' | '-U' => { cmake-define $flag '' '' $trees }
    '-G' => { cmake-generators }
    '--preset' => {
      let kind = match $mode { '--build' => 'build', '--workflow' => 'workflow', _ => 'configure' }
      cmake-presets $kind (if $mode == configure { $trees.source } else { $env.PWD })
    }
    '-t' | '--target' => { cmake-targets $trees.build }
    '--config' => { cmake-configs $trees }
    '--component' => { cmake-components $trees.build }
    _ if $flag in $CMAKE_HELP_LISTS => { cmake-lines $"--help-($CMAKE_HELP_LISTS | get $flag)-list" | str replace -r '\((\d+)\)$' '.$1' }
    _ if $flag in $CMAKE_OPTION_VALUES => { $CMAKE_OPTION_VALUES | get $flag }
    _ if $option != null and ($option.choices | is-not-empty) => { $option.choices }
    _ if $option != null and ($option.placeholder | default '') =~ '(?i)file|dir|path|prefix|cache|script' => { null }
    _ if $option == null or ($option.placeholder == null) => { null }
    _ => { [] }
  }
}

def cmake-complete [before: list<string>, text: string]: nothing -> any {
  let mode_index = $before | enumerate | where item in $CMAKE_MODES | get -o 0.index
  let mode = if $mode_index == null { 'configure' } else { $before | get $mode_index }
  if $mode == '-E' {
    return (if ($before | length) == $mode_index + 1 { cmake-e-commands } else { null })
  }
  if $mode == '-P' or ($mode == '--build' and '--' in $before) {
    return null
  }
  let options = cmake-options $mode
  let prev = $before | last
  if $mode in $CMAKE_TREE_MODES and ($before | length) == $mode_index + 1 and not ($text starts-with '-') {
    let trees = cmake-build-trees
    return (if ($trees | is-empty) or ($text | str contains '/') { null } else { $trees })
  }
  if $prev in [-D -U] {
    return (cmake-define $prev '' $text (cmake-trees $mode ($before | drop 1) $options))
  }
  if ($options | where name == $prev | get -o 0.takes_value | default false) {
    return (cmake-option-values $mode $prev ($before | drop 1) $options)
  }
  if $mode == configure and ($text =~ '^-[DU].') {
    let flag = $text | str substring 0..1
    return (cmake-define $flag $flag ($text | str substring 2..) (cmake-trees $mode $before $options))
  }
  if $text =~ '^--?[^=]+=' {
    let flag = $text | str replace -r '=.*$' ''
    let values = cmake-option-values $mode $flag $before $options
    if $values == null { return null }
    return ($values | each {|v| {value: $"($flag)=($v)"} })
  }
  if ($text starts-with '-') {
    return ($options | each {|o|
      {value: $o.name, description: $o.description, append_whitespace: (not ($o.name ends-with '='))}
    })
  }
  null
}

def "nu-complete cmake" [token: record, place: record] {
  let words = $place.command | skip 1 | each { cmake-unquote }
  try { cmake-complete ($words | drop 1) $token.text } catch { [] }
}

export extern "cmake" [
  ...args: external_arg@"nu-complete cmake"  # options, a source or build tree, or a mode's arguments
]
