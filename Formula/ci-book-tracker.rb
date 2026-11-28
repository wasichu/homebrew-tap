class CiBookTracker < Formula
  desc "Local-first reading tracker for language learners"
  homepage "https://github.com/wasichu/ci-book-tracker"
  url "https://github.com/wasichu/ci-book-tracker/releases/download/v0.3.0/ci-book-tracker-0.3.0-linux-x86_64.tar.gz"
  sha256 "1e5424cb7a527704e258c806fc3962a93687da2aa456f9fbd0c05870509f08b4"
  license "MIT"

  on_macos do
    depends_on macos: :sequoia
    depends_on "ncurses"
    depends_on "openssl@3"

    on_arm do
      url "https://github.com/wasichu/ci-book-tracker/releases/download/v0.3.0/ci-book-tracker-0.3.0-macos-arm64.tar.gz"
      sha256 "3e5f3cc074a36d8ecdf0514ad1b934fed8d93045ba36cc45611150a28e0de815"
    end
    on_intel do
      url "https://github.com/wasichu/ci-book-tracker/releases/download/v0.3.0/ci-book-tracker-0.3.0-macos-x86_64.tar.gz"
      sha256 "5cd4b0927d5618a6dd86f71bf1ad64d126422aa0ec33b378d736b76827ff3d7c"
    end
  end

  on_linux do
    depends_on "patchelf" => :build
    depends_on arch: :x86_64
    depends_on "ncurses"
    depends_on "openssl@3"
    depends_on "zlib"
  end

  def install
    libexec.install Dir["*"]
    bin.write_exec_script libexec/"bin/ci-book-tracker"

    if OS.linux?
      # The upstream archive uses Ubuntu libraries. Prefer the matching Homebrew
      # libraries when installing through this formula, including after bottling.
      libraries = %w[ncurses openssl@3 zlib].map { |name| formula_opt_lib(name).to_s }
      libexec.glob("**/*").select(&:file?).each do |file|
        next if file.binread(4) != "\x7FELF"

        # Homebrew exposes the terminfo API in its combined ncurses library.
        needed = Utils.safe_popen_read("patchelf", "--print-needed", file).lines.map(&:strip)
        if needed.include?("libtinfo.so.6")
          system "patchelf", "--replace-needed", "libtinfo.so.6", "libncursesw.so.6", file
        end

        original_rpath = Utils.safe_popen_read("patchelf", "--print-rpath", file).strip
        rpath = (libraries + original_rpath.split(":")).reject(&:empty?).uniq.join(":")
        system "patchelf", "--set-rpath", rpath, file
      end
    end
  end

  def caveats
    <<~EOS
      Run ci-book-tracker, then open http://localhost:4000.
      Data and the automatically generated session secret live in your user data directory.
      Linux packages require Ubuntu 24.04 or compatible glibc 2.39+.
    EOS
  end

  test do
    assert_match version.to_s, shell_output("#{bin}/ci-book-tracker --version")
    port = free_port
    pid = spawn({ "PORT" => port.to_s, "CI_BOOK_TRACKER_DATA_DIR" => testpath.to_s,
                  "DATABASE_PATH" => (testpath/"reading_log.db").to_s,
                  "SECRET_KEY_BASE" => "a" * 64 },
                (bin/"ci-book-tracker").to_s, out: (testpath/"server.log").to_s, err: [:child, :out])
    begin
      sleep 1
      response = shell_output("curl --fail --silent --retry 30 --retry-connrefused " \
                              "--retry-delay 1 http://127.0.0.1:#{port}")
      assert_match 'id="reading-log-selector"', response
    ensure
      Process.kill("TERM", pid)
      Process.wait(pid)
    end
  end
end
