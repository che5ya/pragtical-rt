Pragtical RT M6 - Cursor Cloud Agents preview

Use a Cursor Cloud Agents API key from your account and a disposable GitHub
repository that you connected to Cursor. The repository must already have a
branch containing at least one commit. Check API access and usage charges
in the Cursor dashboard.

1. Extract to a new writable folder on the Surface RT. Run
   Run-M6-Validation.cmd once. It runs the offline tests and opens Pragtical.
2. Under Tools > Assistant > Cursor Cloud Workspace, choose Enter API Key.
   Wait for the status bar to say Connected. The key is for this session.
3. Choose Start Job. Enter the GitHub HTTPS URL and a branch, then use a
   small prompt. For example:
     Add a new file named rt-m6-check.txt containing M6_OK on your working
     branch. Summarize the change. Leave all other files and branches alone.
   Decline the first confirmation to check that no job is sent. Repeat
   Start Job and approve the one test job. Running the agent may cost money.
4. The editor polls active runs. Use Refresh Job for an immediate check.
   Once it says FINISHED, use Review Result and Open Review Link. Check that
   the new file is on the remote working branch.
5. If you want to validate follow-up and cancellation in the same session,
   use Follow Up on the finished job. While it is active, choose Cancel Run
   and approve. Check the actual status with Refresh Job. If the follow-up
   finishes before you can cancel it, note that in the test reply.
6. Close the editor and answer Y in the same runner. Re-enter the API key
   and use Refresh Job, then Review Result. The existing run should return.
   Close the editor and share only m6-validation.txt.

The job runs in Cursor's remote workspace. Pragtical shows the summary and
GitHub review links for the selected repository. The preview does not apply
changes locally. The report records test outcomes and HTTP status codes.
The API key, repository, prompt, run IDs and remote result are omitted.
