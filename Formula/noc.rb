# Written by packaging/homebrew-formula.sh when v0.4.1 was released. Do not edit.
class Noc < Formula
  desc "Registry and control plane for coding-agent conversations"
  homepage "https://github.com/ahparikh/noc"
  version "0.4.1"

  on_macos do
    on_arm do
      url "https://github.com/ahparikh/noc/releases/download/v0.4.1/noc-darwin-arm64"
      sha256 "43bcd2a313b014a9a5fce07857fb0fdcd1f6ce3f432b3769aaca23addc5c3a0b"
    end
    on_intel do
      url "https://github.com/ahparikh/noc/releases/download/v0.4.1/noc-darwin-amd64"
      sha256 "08af6e399858608f6f6bde3e9b96079d36411f30a2284fa69ffc45425661b226"
    end
  end

  on_linux do
    on_arm do
      url "https://github.com/ahparikh/noc/releases/download/v0.4.1/noc-linux-arm64"
      sha256 "ea596b96013df441ad09fc473d5cb821b6da5dedbcc42efbcb47bdd0adacd3d5"
    end
    on_intel do
      url "https://github.com/ahparikh/noc/releases/download/v0.4.1/noc-linux-amd64"
      sha256 "01e3bf7193d2bd6a3f3bcded00d33523083c497bfe1cad870e41278ef031e110"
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
        https://github.com/ahparikh/noc/releases/download/v0.4.1/zellij-noc.wasm
      See https://github.com/ahparikh/noc#zellij-sidebar
    EOS
  end

  test do
    assert_match version.to_s, shell_output("#{bin}/noc version")
  end
end
