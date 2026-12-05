# frozen_string_literal: true

require "rake/testtask"

Rake::TestTask.new(:test) do |t|
  t.libs << "test"
  t.libs << "lib"
  t.test_files = FileList["test/**/*_test.rb"]
end

begin
  require "rubocop/rake_task"
  RuboCop::RakeTask.new(:lint)
rescue LoadError
  desc "Run RuboCop (install the rubocop gem first)"
  task :lint do
    abort "RuboCop is not available. Run `bundle install`."
  end
end

# Maintainer-only: re-download the four JMdictDB conjugation tables (conj.csv,
# conjo.csv, conotes.csv, kwpos.csv) from upstream into lib/daidai/resources/.
# These tab-separated tables hold all of Daidai's linguistic knowledge and are
# shipped inside the gem, so refresh them whenever upstream JMdictDB changes.
namespace :daidai do
  JMDICTDB = "https://gitlab.com/yamagoya/jmdictdb/-/raw/master/jmdictdb/data"
  RESOURCES = {
    "conj.csv" => "#{JMDICTDB}/conj.csv",
    "conjo.csv" => "#{JMDICTDB}/conjo.csv",
    "conotes.csv" => "#{JMDICTDB}/conotes.csv",
    "kwpos.csv" => "#{JMDICTDB}/kwpos.csv"
  }.freeze
  RESOURCES_DIR = "lib/daidai/resources"

  desc "Sync the bundled JMdictDB conjugation tables from upstream"
  task :sync_resources do
    require "fileutils"

    FileUtils.mkdir_p(RESOURCES_DIR)
    RESOURCES.each do |file, url|
      dest = File.join(RESOURCES_DIR, file)
      sh "curl", "-fsSL", url, "-o", dest
      puts "synced #{file}"
    end
    puts "Done. Review the diff before committing."
  end

  desc "Alias for daidai:sync_resources"
  task sync: :sync_resources

  # The Yomitan commit of the Japanese transforms Daidai::Transforms merges
  # daidai's own rules onto, and of the test cases test/references/yomitan.tsv
  # holds them to (tasks/references.rake). Move the pin, run sync_transforms and
  # references:refresh, then review the diff and the ledgers
  # UPDATE_REFERENCES=1 rake test rewrites.
  YOMITAN_COMMIT = "e7334a96106a6c74e6fa75bd33a5ea1219d92712"
  TRANSFORMS_FILE = "#{RESOURCES_DIR}/japanese-transforms.json".freeze

  # Yomitan's japanese-transforms.js at `commit` as the JSON daidai vendors,
  # converted by evaluating the module in node.
  def yomitan_transforms(commit)
    require "open-uri"
    require "open3"

    url = "https://raw.githubusercontent.com/yomidevs/yomitan/#{commit}/ext/js/language/ja/japanese-transforms.js"
    json, status = Open3.capture2("node", "script/yomitan_transforms.mjs", stdin_data: URI.parse(url).open(&:read))
    abort "script/yomitan_transforms.mjs failed on Yomitan #{commit}" unless status.success?
    json
  end

  desc "Generate resources/japanese-transforms.json from Yomitan at the pinned commit"
  task :sync_transforms do
    File.write(TRANSFORMS_FILE, yomitan_transforms(YOMITAN_COMMIT))
    puts "Wrote #{TRANSFORMS_FILE} from Yomitan #{YOMITAN_COMMIT}. Review the diff before committing."
  end

  desc "Fail if the vendored Yomitan transforms are not the pinned commit's, or Yomitan has changed them since"
  task :check_transforms do
    pinned = yomitan_transforms(YOMITAN_COMMIT)
    abort "#{TRANSFORMS_FILE} is not Yomitan #{YOMITAN_COMMIT}'s: run `rake daidai:sync_transforms`." \
      unless File.read(TRANSFORMS_FILE) == pinned
    abort "Yomitan's master changes the Japanese transforms since #{YOMITAN_COMMIT}: move the pin." \
      unless yomitan_transforms("master") == pinned
    puts "Vendored Yomitan transforms match #{YOMITAN_COMMIT} and Yomitan's master."
  end

  desc "Fail if the bundled JMdictDB tables have drifted from upstream"
  task :check_resources do
    Rake::Task["daidai:sync_resources"].invoke
    out = `git status --porcelain #{RESOURCES_DIR}`
    if out.empty?
      puts "Bundled resources match upstream JMdictDB — clean."
    else
      puts "Bundled resources are stale relative to upstream JMdictDB:"
      puts out
      abort "Run `rake daidai:sync_resources` and commit the diff."
    end
  end
end

load File.expand_path("lib/daidai/release.rake", __dir__)
load File.expand_path("tasks/references.rake", __dir__)

task default: %i[lint test]

# Sign off only after the checks pass: lint + test are prerequisites, so rake
# aborts before the signoff body runs if either fails. This makes "green, then
# sign off" the one easy path (raw `gh signoff -f` still bypasses it — gh-signoff
# is trust-based). `-f` is needed because jj leaves git's HEAD detached.
desc "Run lint + tests, then sign off the commit via gh-signoff (only if they pass)"
task signoff: %i[lint test] do
  sh "gh signoff create -f"
end
