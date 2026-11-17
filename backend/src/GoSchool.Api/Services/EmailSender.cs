using System.Net;
using System.Net.Mail;

namespace GoSchool.Api.Services;

// shortcut: System.Net.Mail over plain SMTP, sent inline with the request; move to MailKit or a mail API when volume or deliverability matters
public class EmailSender(IConfiguration config, IHostEnvironment env, ILogger<EmailSender> logger)
{
    public async Task SendAsync(string to, string subject, string body)
    {
        var smtp = config.GetSection("Smtp");
        var host = smtp["Host"];
        if (string.IsNullOrWhiteSpace(host))
        {
            // Without SMTP the message is only readable in a developer's console, never in production logs.
            if (env.IsDevelopment()) logger.LogWarning("SMTP not configured. Email to {To}: {Subject}\n{Body}", to, subject, body);
            else logger.LogError("SMTP not configured; email to {To} was not sent", to);
            return;
        }

        using var client = new SmtpClient(host, smtp.GetValue("Port", 587))
        {
            EnableSsl = true,
            Credentials = new NetworkCredential(smtp["User"], smtp["Password"]),
        };
        await client.SendMailAsync(new MailMessage(smtp["From"] ?? smtp["User"]!, to, subject, body));
    }
}
