<div class="chae-wrapper">
  <div style="text-align: right">
    <a class="wp-block-button__link has-background has-vivid-cyan-blue-background-color" href="#kontakt">Abmelden</a>
  </div>
  <div class="chae-public-content">
    <h3><b>Chäschtli <?php echo esc_html($stufenName) ?></b></h3>
    <?php if($expired){ ?>
      <p>Keine aktuellen Informationen verfügbar.</p>
    <?php } else { ?>
      <h6>Treffpunkt</h6><p><?php echo $zeit ?><br><?php echo esc_html($chaeschtli->wo) ?></p>
      <h6>Infos</h6><p><?php echo nl2br(esc_html($chaeschtli->infos)) ?></p>
      <h6>Mitnehmen</h6><p><?php echo nl2br(esc_html($chaeschtli->mitnehmen)) ?></p>
    <?php }; ?>
  </div>
</div>
