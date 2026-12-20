# Written by packaging/homebrew-formula.sh when v0.5.1 was released. Do not edit.
class Noc < Formula
  desc "Registry and control plane for coding-agent conversations"
  homepage "https://github.com/ahparikh/noc"
  version "0.5.1"

  on_macos do
    on_arm do
      url "https://github.com/ahparikh/noc/releases/download/v0.5.1/noc-darwin-arm64"
      sha256 "e9140384d2f9e3923739cd0cddc90172bb02f369dec2ff82aa55416801ee655b"
    end
    on_intel do
      url "https://github.com/ahparikh/noc/releases/download/v0.5.1/noc-darwin-amd64"
      sha256 "9b8d9dd9835ac0a6b124cad69ad62f5f389ac2468d67e919ef5e003936b8e772"
    end
  end

  on_linux do
    on_arm do
      url "https://github.com/ahparikh/noc/releases/download/v0.5.1/noc-linux-arm64"
      sha256 "6a2fafd9e8f7537ae3d2654257a3c0f38fd8398499fb7e22c199a894f906340d"
    end
    on_intel do
      url "https://github.com/ahparikh/noc/releases/download/v0.5.1/noc-linux-amd64"
      sha256 "9594ff2939097d005dc043cb6477a2e0697e7a807a1656b0e01e8011d1e2f9c6"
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
        https://github.com/ahparikh/noc/releases/download/v0.5.1/zellij-noc.wasm
      See https://github.com/ahparikh/noc#zellij-sidebar
    EOS
  end

  test do
    assert_match version.to_s, shell_output("#{bin}/noc version")
  end
end
