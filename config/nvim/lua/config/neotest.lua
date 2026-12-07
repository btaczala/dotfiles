-- neotest + neotest-ctest for CMake projects, using cmake-tools as the source
-- of truth for the build tree.
--
-- neotest-ctest finds the CTest dir by scanning the project root for the first
-- CTestTestfile.cmake, which misses preset build dirs (build/debug) and picks
-- an arbitrary one when there are several. Instead use the build directory
-- cmake-tools has selected, and pass its build type as `-C` so multi-config
-- generators (Ninja Multi-Config) see the tests. `-C` has to reach both the
-- `--show-only` listing and the run itself: the adapter selects tests by
-- index (-I 0,0,0,N), and the indices differ with and without -C.

local nio = require('nio')
local ctest = require('neotest-ctest.ctest')

local original_new = ctest.new

-- Build dir and build type from cmake-tools, or nil when it has no configured
-- build tree with tests. Called inside a nio task (possibly a luv callback):
-- plain table reads and vim.uv only, no vim.fn.
local function cmake_tools_build()
  local ok, cmake = pcall(require, 'cmake-tools')
  if not ok then return nil end
  local dir = cmake.get_build_directory()
  dir = dir and dir.filename and vim.fs.normalize(dir.filename)
  if not dir or not vim.uv.fs_stat(dir .. '/CTestTestfile.cmake') then return nil end
  local build_type = cmake.get_build_type()
  if type(build_type) ~= 'string' or not build_type:match('^[%w_]+$') then build_type = nil end
  return dir, build_type
end

function ctest:new(root)
  local test_dir, build_type = cmake_tools_build()
  if not test_dir then return original_new(self, root) end

  local session = setmetatable({
    _test_dir = test_dir,
    _output_junit_path = nio.fn.tempname(),
    _output_log_path = nio.fn.tempname(),
  }, { __index = ctest })

  if build_type then
    function session:run(args)
      return ctest.run(self, vim.list_extend({ '-C', build_type }, args or {}))
    end
    function session:command(args)
      return ctest.command(self, vim.list_extend({ '-C', build_type }, args or {}))
    end
  end

  local version = session:run({ '--version' }) or ''
  local major, minor = version:match('(%d+)%.(%d+)%.%d+')
  major, minor = tonumber(major), tonumber(minor)
  if not major or major < 3 or (major == 3 and minor < 21) then
    error('CTest version 3.21+ is required (got: ' .. vim.trim(version) .. ')')
  end

  return session
end

-- The catch2/doctest test queries open the argument list with an anchored
-- optional node, `. (identifier) ? @test.fixture`, which never matches with
-- nvim 0.12's tree-sitter: no TEST_CASE is found, run-nearest runs nothing.
-- Spell it as an alternation (works for TEST_CASE and TEST_CASE_METHOD alike).
for _, name in ipairs({ 'catch2', 'doctest' }) do
  local framework = require('neotest-ctest.framework.' .. name)
  framework.tests_query = framework.tests_query:gsub(
    '%. %(identifier%) %? @test%.fixture%s*%. %(string_literal %(string_content%) @test%.name %)',
    '. [ (string_literal (string_content) @test.name ) ((identifier) @test.fixture . (string_literal (string_content) @test.name )) ]'
  )
end

-- foo_test.cpp, foo-tests.cpp, FooTest.cpp, FooTests.cpp, test_foo.cpp.
-- Not "latest.cpp": the suffix must follow _ / - or a lowercase-to-Test hump.
local function is_test_file(path)
  local stem, ext = vim.fs.basename(path):match('^(.+)%.(%w+)$')
  if not (ext == 'cpp' or ext == 'cc' or ext == 'cxx') then return false end
  return stem:match('[_%-][Tt]ests?$') ~= nil
    or stem:match('%lTests?$') ~= nil
    or stem:match('^[Tt]ests?[_%-]') ~= nil
end

require('neotest').setup({
  adapters = {
    require('neotest-ctest').setup({
      is_test_file = is_test_file,
      dap_adapter = 'lldb', -- dap.adapters.lldb in config/dap.lua
    }),
  },
})
