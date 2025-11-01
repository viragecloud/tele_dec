# Publishing TeleDec to Hex

This document outlines the steps to publish TeleDec to Hex.pm under the Virage organization.

## Prerequisites

1. You must be a member of the `virage` organization on Hex.pm
2. You must have the Hex client installed (comes with Elixir/Mix)
3. You must be authenticated with Hex: `mix hex.user auth`

## Pre-Publishing Checklist

All items below are already completed:

- [x] Updated `mix.exs` with package metadata
  - Description
  - Package configuration (organization, licenses, links, files)
  - Documentation configuration
  - Source URL and homepage URL
- [x] Created `LICENSE` file (MIT)
- [x] Created `CHANGELOG.md` with release notes
- [x] Updated `README.md` with comprehensive documentation
- [x] All tests pass: `mix test`
- [x] No Credo issues: `mix credo --strict`
- [x] Package builds successfully: `mix hex.build --unpack`

## Publishing Steps

### 1. Verify Package Contents

```bash
mix hex.build --unpack
```

This will show you exactly what will be included in the package. Verify that:
- All necessary files are included
- No sensitive files are included
- The description looks correct
- Organization is set to "virage"

### 2. Generate Documentation (Optional but Recommended)

```bash
mix docs
```

This generates the documentation locally. Open `doc/index.html` to preview how it will look on HexDocs.

### 3. Publish to Hex

For the first release:

```bash
mix hex.publish
```

This will:
1. Build the package
2. Show you a summary of what will be published
3. Ask for confirmation
4. Upload the package to Hex.pm under the virage organization
5. Upload the documentation to HexDocs

You'll be asked to confirm several things:
- Package metadata (name, version, organization)
- Files to be included
- Publishing to the organization

Type `Y` to confirm each step.

### 4. Verify Publication

After publishing, verify that:
1. The package appears at: https://hex.pm/packages/tele_dec
2. The organization is correctly set to "virage"
3. Documentation is available at: https://hexdocs.pm/tele_dec
4. The README renders correctly
5. All links work (GitHub, license, etc.)

### 5. Create Git Tag

After successful publication, tag the release in Git:

```bash
git tag -a v0.1.0 -m "Release v0.1.0"
git push origin v0.1.0
```

### 6. Create GitHub Release

Go to GitHub and create a release:
1. Navigate to https://github.com/viragecloud/tele_dec/releases
2. Click "Create a new release"
3. Choose tag: v0.1.0
4. Release title: "v0.1.0 - Initial Release"
5. Copy the contents from CHANGELOG.md for the description
6. Publish the release

## Updating the Package

For future releases:

1. Update `CHANGELOG.md` with new changes
2. Bump version in `mix.exs`
3. Run tests: `mix test`
4. Run Credo: `mix credo --strict`
5. Build package: `mix hex.build --unpack`
6. Publish: `mix hex.publish`
7. Tag the release: `git tag -a v0.x.x -m "Release v0.x.x"`
8. Push tag: `git push origin v0.x.x`
9. Create GitHub release

## Troubleshooting

### Authentication Issues

If you get authentication errors:
```bash
mix hex.user auth
```

### Organization Access

If you can't publish to the organization:
- Verify you're a member: `mix hex.organization list`
- Contact the organization owner to grant publish permissions

### Package Name Already Taken

If the package name is already taken by someone else:
- Choose a different name
- Update `mix.exs` app name
- Update all references in documentation

## Package Information

- **Package Name**: `tele_dec`
- **Organization**: `virage`
- **Current Version**: `0.1.0`
- **License**: MIT
- **Repository**: https://github.com/viragecloud/tele_dec
- **Documentation**: https://hexdocs.pm/tele_dec

## Support

For issues with publishing:
- Hex documentation: https://hex.pm/docs/publish
- Hex support: support@hex.pm
