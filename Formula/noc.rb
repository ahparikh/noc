# Written by packaging/homebrew-formula.sh when v0.6.1 was released. Do not edit.
class Noc < Formula
  desc "Registry and control plane for coding-agent conversations"
  homepage "https://github.com/ahparikh/noc"
  version "0.6.1"

  on_macos do
    on_arm do
      url "https://github.com/ahparikh/noc/releases/download/v0.6.1/noc-darwin-arm64"
      sha256 "c5f219e6de6396aea0929db380feb7c8140f26f150cc9cb090b8657a29950ca9"
    end
    on_intel do
      url "https://github.com/ahparikh/noc/releases/download/v0.6.1/noc-darwin-amd64"
      sha256 "fd9b7f0bc90a19bb5f4602aad0f5242bb4e753ef33e5b09212f1ba4f31f2d6a5"
    end
  end

  on_linux do
    on_arm do
      url "https://github.com/ahparikh/noc/releases/download/v0.6.1/noc-linux-arm64"
      sha256 "e5a39bf1999a12285e9364f4ec670ff836eec2ea13f9e81d543ee03f6d98bd12"
    end
    on_intel do
      url "https://github.com/ahparikh/noc/releases/download/v0.6.1/noc-linux-amd64"
      sha256 "c6897699d20d6dd0f0c7bfd11d8a5e3d18e57150a3be05ae1141cc2649f7a43e"
    end
  end

  def install
    bin.install Dir["noc-*"].first => "noc"
  end

  def caveats
    <<~EOS
      Set noc up once:
        noc setup          # install the Claude Code and Codex hook handlers
        noc server --bg    # start the registry server
        noc doctor

      After an upgrade, restart the server:
        noc server restart

      The Zellij sidebar is set up once, in your own Zellij configuration,
      and loads its plugin by URL from the same release:
        https://github.com/ahparikh/noc/releases/download/v0.6.1/zellij-noc.wasm
      See https://github.com/ahparikh/noc#zellij-sidebar
    EOS
  end

  test do
    assert_match version.to_s, shell_output("#{bin}/noc version")
  end
end
