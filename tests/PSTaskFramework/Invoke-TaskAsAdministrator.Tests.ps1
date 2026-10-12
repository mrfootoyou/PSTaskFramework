<#
.DESCRIPTION
    Unit tests for Invoke-TaskAsAdministrator.
.NOTES
    SPDX-License-Identifier: Unlicense
    Source: http://github.com/mrfootoyou/pstaskframework
#>
#Requires -Version 7.4

param()

Describe 'PSTaskFramework Module' {
    . "$PSScriptRoot/setup.ps1"

    Context 'Invoke-TaskAsAdministrator' {
        BeforeEach {
            $dummyBuildScript = New-Item $TestDrive/build.ps1 -Force
            $TaskContext = Initialize-TaskFramework -BuildScriptPath $dummyBuildScript
            $TaskContext.WorkingDirectory = $TestDrive

            $global:LASTEXITCODE = 0

            Mock Get-Process -ModuleName PSTaskFramework {
                [PSCustomObject]@{ Path = 'C:\Program Files\PowerShell\7\pwsh.exe' }
            }
            Mock Start-Process -ModuleName PSTaskFramework {
                [PSCustomObject]@{ ExitCode = 23 }
            }
            Mock Write-Host -ModuleName PSTaskFramework { }
        }

        It 'elevates the requested task with its arguments and preserves the process exit code' {
            Task 'publish' {}
            $extraScriptArgs = @{ Configuration = 'Release' }

            Invoke-TaskAsAdministrator -TaskName 'publish' -TaskArgs @('package.zip') `
                -ExtraScriptArgs $extraScriptArgs -DoNotWaitForKeyPress

            $global:LASTEXITCODE | Should -Be 23
            Should -Invoke Start-Process -ModuleName PSTaskFramework -Times 1 -Exactly `
                -ParameterFilter {
                $encodedCommand = $ArgumentList.where({ $_ -eq '-encodedcommand' }, 'skip')[1]
                $command = [Text.Encoding]::Unicode.GetString(
                    [Convert]::FromBase64String($encodedCommand)
                )
                $FilePath | Should -Be 'C:\Program Files\PowerShell\7\pwsh.exe'
                $WorkingDirectory | Should -Be $TaskContext.WorkingDirectory.FullName
                $Verb | Should -Be 'RunAs'
                $Wait | Should -BeTrue
                $PassThru | Should -BeTrue
                $command | Should -BeLikeExactly "*`nadminTask *"
                $command | Should -BeLikeExactly "* -BuildScriptPath:'$($TaskContext.BuildScriptPath)'*"
                $command | Should -BeLikeExactly "* -TaskName:'publish'*"
                $command | Should -BeLikeExactly "* -TaskArgs:@('package.zip')*"
                $command | Should -BeLikeExactly "* -DoNotWaitForKeyPress:`$True*"
                $command | Should -BeLikeExactly "* -ExtraScriptArgs:@{Configuration = 'Release'}*"
                $True
            }
        }

        It 'executes the active task' {
            Task foo {}
            $TaskContext.CurrentTask = $TaskContext.AllTasks['foo']

            Invoke-TaskAsAdministrator -TaskArgs @()

            $global:LASTEXITCODE | Should -Be 23
            Should -Invoke Start-Process -ModuleName PSTaskFramework -Times 1 -Exactly
        }

        It 'fails when there is no active task' {
            { Invoke-TaskAsAdministrator } | Should -Throw 'No current task in context.'

            Should -Invoke Start-Process -ModuleName PSTaskFramework -Times 0 -Exactly
        }

        It 'fails to launch unknown task' {
            { Invoke-TaskAsAdministrator -TaskName 'unknown' } | Should -Throw 'Task ''unknown'' not found.'

            Should -Invoke Start-Process -ModuleName PSTaskFramework -Times 0 -Exactly
        }

        It 'passes environment variables by name to the elevated task' {
            Task 'foo' {}
            $env:TEST_VAR = 'TestValue'

            Invoke-TaskAsAdministrator -TaskName 'foo' -TaskArgs @() -EnvVars 'TEST_VAR'

            $global:LASTEXITCODE | Should -Be 23
            Should -Invoke Start-Process -ModuleName PSTaskFramework -Times 1 -Exactly `
                -ParameterFilter {
                $encodedCommand = $ArgumentList.where({ $_ -eq '-encodedcommand' }, 'skip')[1]
                $command = [Text.Encoding]::Unicode.GetString(
                    [Convert]::FromBase64String($encodedCommand)
                )
                $command | Should -BeLikeExactly "* -EnvVars:@{TEST_VAR = 'TestValue'}*"
                $True
            }
        }

        It 'passes environment variables hashtable to the elevated task' {
            Task 'foo' {}

            Invoke-TaskAsAdministrator -TaskName 'foo' -TaskArgs @() -EnvVars @{TEST_VAR = 'TestValue2' }

            $global:LASTEXITCODE | Should -Be 23
            Should -Invoke Start-Process -ModuleName PSTaskFramework -Times 1 -Exactly `
                -ParameterFilter {
                $encodedCommand = $ArgumentList.where({ $_ -eq '-encodedcommand' }, 'skip')[1]
                $command = [Text.Encoding]::Unicode.GetString(
                    [Convert]::FromBase64String($encodedCommand)
                )
                $command | Should -BeLikeExactly "* -EnvVars:@{TEST_VAR = 'TestValue2'}*"
                $True
            }
        }

        It 'passes environment variables to remove to the elevated task' {
            Task 'foo' {}

            Invoke-TaskAsAdministrator -TaskName 'foo' -TaskArgs @() -EnvVars @{REMOVE_ME = $Null }

            $global:LASTEXITCODE | Should -Be 23
            Should -Invoke Start-Process -ModuleName PSTaskFramework -Times 1 -Exactly `
                -ParameterFilter {
                $encodedCommand = $ArgumentList.where({ $_ -eq '-encodedcommand' }, 'skip')[1]
                $command = [Text.Encoding]::Unicode.GetString(
                    [Convert]::FromBase64String($encodedCommand)
                )
                $command | Should -BeLikeExactly '* -EnvVars:@{REMOVE_ME = $null}*'
                $True
            }
        }
    }
}
