# Written by packaging/homebrew-formula.sh when v0.6.0 was released. Do not edit.
class Noc < Formula
  desc "Registry and control plane for coding-agent conversations"
  homepage "https://github.com/ahparikh/noc"
  version "0.6.0"

  on_macos do
    on_arm do
      url "https://github.com/ahparikh/noc/releases/download/v0.6.0/noc-darwin-arm64"
      sha256 "ea04906d403c9b5298a9fefd072af89cc3407e7a01d992abc720bfa1e930c1a5"
    end
    on_intel do
      url "https://github.com/ahparikh/noc/releases/download/v0.6.0/noc-darwin-amd64"
      sha256 "afe46dc96fe806790a1ea0ea2597886ee98f6391ba3d352da4141911b48f5060"
    end
  end

  on_linux do
    on_arm do
      url "https://github.com/ahparikh/noc/releases/download/v0.6.0/noc-linux-arm64"
      sha256 "2914f4f5bee0bfda537363a508497da408620e4badc0dd2806f149fc8b3bf328"
    end
    on_intel do
      url "https://github.com/ahparikh/noc/releases/download/v0.6.0/noc-linux-amd64"
      sha256 "4ae4110e0e97616b301e72409d4f1489ba8b76ebae03e55191cbe84694cddecf"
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
        https://github.com/ahparikh/noc/releases/download/v0.6.0/zellij-noc.wasm
      See https://github.com/ahparikh/noc#zellij-sidebar
    EOS
  end

  test do
    assert_match version.to_s, shell_output("#{bin}/noc version")
  end
end
