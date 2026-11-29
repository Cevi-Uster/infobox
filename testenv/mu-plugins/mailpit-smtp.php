<?php
/*
 * Plugin Name: Mailpit SMTP (testenv)
 * Description: Leitet alle ausgehenden Mails an den Mailpit-Container. Es wird nichts nach aussen zugestellt.
 */
add_action('phpmailer_init', function ($phpmailer) {
  $phpmailer->isSMTP();
  $phpmailer->Host = 'mailpit';
  $phpmailer->Port = 1025;
  $phpmailer->SMTPAuth = false;
  $phpmailer->SMTPSecure = '';
  $phpmailer->SMTPAutoTLS = false;
});
add_filter('wp_mail_from', function () { return 'wordpress@example.test'; });
